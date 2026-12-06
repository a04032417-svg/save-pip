"""Browser QA for Save Pip: all reference solutions in the real client, real mouse drawing, panels, perf, screenshots."""
import asyncio, json, os, subprocess, sys, time
from playwright.async_api import async_playwright
ROOT = os.path.join(os.path.dirname(__file__), '..')
DIST = os.path.join(ROOT, 'dist'); OUT = os.path.join(ROOT, 'qa'); os.makedirs(OUT, exist_ok=True)
MOCK = open(os.path.join(os.path.dirname(__file__), 'mock_bridge.js')).read()
CHROME = os.environ.get('CHROME', '/usr/bin/google-chrome')
report = {'errors': [], 'ref_fail': [], 'checks': {}}

async def page_for(b, vw, vh, lang='en', touch=False):
    ctx = await b.new_context(viewport={'width': vw, 'height': vh}, device_scale_factor=1, has_touch=touch)
    pg = await ctx.new_page()
    pg.on('pageerror', lambda e: report['errors'].append(f'{vw}x{vh} {e}'))
    pg.on('console', lambda m: report['errors'].append(f'{vw}x{vh} {m.text}') if m.type == 'error' and '404' not in m.text else None)
    await pg.route('**/playgama-bridge.js', lambda r: r.fulfill(status=200, content_type='application/javascript', body=MOCK))
    await pg.goto(f'http://127.0.0.1:8766/index.html?lang={lang}')
    await pg.wait_for_timeout(700)
    return pg

async def main():
    srv = subprocess.Popen([sys.executable, '-m', 'http.server', '8766', '--bind', '127.0.0.1'], cwd=DIST, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.8)
    try:
        async with async_playwright() as p:
            b = await p.chromium.launch(executable_path=CHROME if os.path.exists(CHROME) else None)
            pg = await page_for(b, 1280, 720)
            await pg.screenshot(path=f'{OUT}/desk_title.png')
            n = await pg.evaluate('window.__pip.count')
            for i in range(n):
                r = await pg.evaluate(f'(() => {{ window.__pip.load({i}); const ok = window.__pip.playRef(); return [ok, window.__pip.fastForward(), window.__pip.level().id]; }})()')
                if not (r[0] and r[1] == 'won'): report['ref_fail'].append(r)
            report['checks']['levels'] = n
            # win panel + lose panel
            await pg.evaluate('(() => { window.__pip.load(4); window.__pip.playRef(); window.__pip.fastForward(); })()'); await pg.wait_for_timeout(1800)
            await pg.screenshot(path=f'{OUT}/desk_win.png')
            await pg.evaluate('(() => { window.__pip.load(12); })()'); await pg.wait_for_timeout(300)
            await pg.screenshot(path=f'{OUT}/desk_w2_ready.png')
            # real mouse drawing on level 1-1 using the reference path
            await pg.evaluate('window.__pip.load(0)'); await pg.wait_for_timeout(300)
            pts = await pg.evaluate('window.__pip.level().ref.pts.map(p => window.__pip.toScreen(p[0], p[1]))')
            await pg.mouse.move(pts[0][0], pts[0][1]); await pg.mouse.down()
            for q in pts[1:]: await pg.mouse.move(q[0], q[1], steps=2)
            await pg.mouse.up(); await pg.wait_for_timeout(1500)
            await pg.screenshot(path=f'{OUT}/desk_running.png')
            st = await pg.evaluate('window.__pip.state'); report['checks']['mouse_draw_started'] = st
            await pg.wait_for_timeout(int(1000 * 6.5))
            report['checks']['mouse_draw_outcome'] = await pg.evaluate('window.__pip.outcome')
            # lose: tiny stroke far from Pip on a bee level
            await pg.evaluate('window.__pip.load(9)'); await pg.wait_for_timeout(300)
            hero = await pg.evaluate('(() => { const l = window.__pip.level(); return window.__pip.toScreen(l.hero.x + 2.2, l.hero.y + 2.6); })()')
            await pg.mouse.move(hero[0], hero[1]); await pg.mouse.down(); await pg.mouse.move(hero[0] - 45, hero[1], steps=4); await pg.mouse.up()
            await pg.wait_for_timeout(8000)
            report['checks']['lose_outcome'] = await pg.evaluate('window.__pip.outcome')
            await pg.screenshot(path=f'{OUT}/desk_lose.png')
            # perf with 4x CPU throttling on the busiest bee level, real time
            cdp = await pg.context.new_cdp_session(pg); await cdp.send('Emulation.setCPUThrottlingRate', {'rate': 4})
            await pg.evaluate('(() => { window.__pip.load(9); window.__pip.playRef(); })()')
            fps = await pg.evaluate('new Promise(r => { let n = 0; const s = performance.now(); (function f(){ n++; if (performance.now() - s < 3000) requestAnimationFrame(f); else r(n / 3); })(); })')
            report['checks']['fps_cpu4x'] = round(fps, 1)
            await cdp.send('Emulation.setCPUThrottlingRate', {'rate': 1})
            # mobile portrait, Arabic
            mp = await page_for(b, 390, 844, 'ar', True)
            await mp.screenshot(path=f'{OUT}/mob_ar_title.png')
            await mp.evaluate('(() => { window.__pip.load(0); })()'); await mp.wait_for_timeout(900)
            await mp.screenshot(path=f'{OUT}/mob_ar_tutorial.png')
            await mp.evaluate('(() => { window.__pip.load(25); window.__pip.playRef(); })()'); await mp.wait_for_timeout(2500)
            await mp.screenshot(path=f'{OUT}/mob_ar_w3_running.png')
            # resize mid-level must not break
            await mp.set_viewport_size({'width': 844, 'height': 390}); await mp.wait_for_timeout(400)
            await mp.screenshot(path=f'{OUT}/mob_landscape_resized.png')
            report['checks']['after_resize_state'] = await mp.evaluate('window.__pip.state')
            await b.close()
    finally:
        srv.terminate()
    print(json.dumps(report, ensure_ascii=False))
    ok = not report['errors'] and not report['ref_fail'] and report['checks'].get('mouse_draw_outcome') == 'won' and report['checks'].get('lose_outcome') == 'lost'
    sys.exit(0 if ok else 1)
asyncio.run(main())
