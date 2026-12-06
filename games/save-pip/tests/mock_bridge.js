(function(){
  const handlers = {};
  const on = (n, f) => { (handlers[n] = handlers[n] || []).push(f); };
  const emit = (n, v) => (handlers[n] || []).forEach(f => f(v));
  const store = {};
  window.__mock = { msgs: [], ads: [], emit };
  window.bridge = {
    initialize: () => Promise.resolve(),
    setGameLoadingProgress: (p) => window.__mock.msgs.push('progress:' + p),
    platform: { language: (new URLSearchParams(location.search).get('lang') || 'en'), isAudioEnabled: true, isPaused: false, on, sendMessage: (m) => window.__mock.msgs.push(m) },
    advertisement: { isRewardedSupported: true, isInterstitialSupported: true, on,
      showInterstitial: () => { window.__mock.ads.push('inter'); emit('interstitial_state_changed', 'loading'); setTimeout(() => { emit('interstitial_state_changed', 'opened'); setTimeout(() => emit('interstitial_state_changed', 'closed'), 300); }, 100); },
      showRewarded: () => { window.__mock.ads.push('rewarded'); emit('rewarded_state_changed', 'loading'); setTimeout(() => { emit('rewarded_state_changed', 'opened'); emit('rewarded_state_changed', 'rewarded'); setTimeout(() => emit('rewarded_state_changed', 'closed'), 300); }, 100); } },
    storage: { get: (k) => Promise.resolve(store[k] ? JSON.parse(store[k]) : null), set: (k, v) => { store[k] = v; return Promise.resolve(); } },
  };
})();
