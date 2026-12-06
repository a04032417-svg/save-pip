/* Bundles the game into dist/: index.html, planck.min.js, game.js (sim + levels + client), bridge config. */
'use strict';
const fs = require('fs'), path = require('path');
const R = (...p) => path.join(__dirname, '..', ...p);
const levels = [];
for (const w of [1, 2, 3]) {
  const f = R('levels', `world${w}.json`);
  if (!fs.existsSync(f)) throw new Error('missing ' + f);
  for (const L of JSON.parse(fs.readFileSync(f, 'utf8'))) {
    if (!L) throw new Error('world ' + w + ' has a missing level');
    const { stats, ...keep } = L; levels.push(keep);
  }
}
fs.mkdirSync(R('dist'), { recursive: true });
const js = [fs.readFileSync(R('src', 'sim.js'), 'utf8'), 'window.DR_LEVELS=' + JSON.stringify(levels) + ';', fs.readFileSync(R('src', 'game.js'), 'utf8')].join('\n');
fs.writeFileSync(R('dist', 'game.js'), js);
fs.copyFileSync(R('vendor', 'planck.min.js'), R('dist', 'planck.min.js'));
// photoreal art (generated on Kaggle) -> dist/assets; the preview embeds it as data URLs
const ART = R('assets', 'out'); let artJs = '';
if (fs.existsSync(path.join(ART, 'manifest.json'))) {
  fs.mkdirSync(R('dist', 'assets'), { recursive: true });
  const man = JSON.parse(fs.readFileSync(path.join(ART, 'manifest.json'), 'utf8')); delete man.log;
  const files = {};
  for (const f of fs.readdirSync(ART)) {
    fs.copyFileSync(path.join(ART, f), R('dist', 'assets', f));
    if (/\.(png|jpg)$/.test(f)) files[f] = `data:image/${f.endsWith('png') ? 'png' : 'jpeg'};base64,` + fs.readFileSync(path.join(ART, f)).toString('base64');
  }
  artJs = 'window.DR_ASSETS=' + JSON.stringify({ manifest: man, files }) + ';';
}
fs.writeFileSync(R('dist', 'playgama-bridge-config.json'), JSON.stringify({ sendAnalyticsEvents: true, game: { adaptToSafeArea: true } }, null, 2));
fs.writeFileSync(R('dist', 'index.html'), `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">
<title>Save Pip! Draw to Protect</title>
<style>html,body{margin:0;height:100%;overflow:hidden;background:#8fd3ff}body{touch-action:none;user-select:none;-webkit-user-select:none;-webkit-touch-callout:none}canvas{display:block;width:100vw;height:100vh;outline:none}</style>
</head><body><canvas id="c"></canvas>
<script src="https://bridge.playgama.com/v2/stable/playgama-bridge.js"></script>
<script src="planck.min.js"></script>
<script src="game.js"></script>
</body></html>
`);
const size = ['index.html', 'planck.min.js', 'game.js'].reduce((a, f) => a + fs.statSync(R('dist', f)).size, 0);
console.log(`built ${levels.length} levels, dist size ${(size / 1024).toFixed(0)} KB`);
// single-file preview (no platform SDK) for quick review on any device
const inline = fs.readFileSync(R('dist', 'index.html'), 'utf8')
  .replace('<script src="https://bridge.playgama.com/v2/stable/playgama-bridge.js"></script>\n', '')
  .replace('<script src="planck.min.js"></script>', () => '<script>' + fs.readFileSync(R('dist', 'planck.min.js'), 'utf8') + '</script>')
  .replace('<script src="game.js"></script>', () => '<script>' + artJs + '</script><script>' + fs.readFileSync(R('dist', 'game.js'), 'utf8') + '</script>');
fs.writeFileSync(R('dist', 'Save-Pip-preview.html'), inline);
