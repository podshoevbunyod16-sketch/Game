'use strict';
// Only the Android host exposes this bounded computation bridge. Browsers keep JS fallback.
(() => {
  let bridge = null;
  try { if (window.AndroidRTS && window.AndroidRTS.isAvailable()) bridge = window.AndroidRTS; } catch (_) { /* native library unavailable */ }
  const api = {
    available: !!bridge, enabled: false, setEnabled(value) { this.enabled = !!value && !!bridge; }, calls: 0, lastMilliseconds: 0, error: '',
    separate(units) {
      // Serialization/bridge overhead can exceed the JS loop for tiny armies.
      if (!api.enabled || !bridge || units.length < 32 || units.length > 256) return false;
      try {
        const started = performance.now();
        const packed = units.map(u => [u.x,u.y,u.r,u.def.flying?1:0].join(',')).join(';');
        const result = JSON.parse(bridge.separate(packed));
        if (!Array.isArray(result) || result.length !== units.length || !result.every(p => Array.isArray(p) && p.length === 2 && Number.isFinite(p[0]) && Number.isFinite(p[1]) && p[0] >= 16 && p[0] <= 3184 && p[1] >= 16 && p[1] <= 2544)) throw Error('Invalid native collision result');
        // Commit only after validating the complete snapshot; no partial updates on failure.
        result.forEach((p,i) => { units[i].x=p[0]; units[i].y=p[1]; });
        api.calls++; api.lastMilliseconds = performance.now()-started; return true;
      } catch (error) {
        api.error = String(error.message || error); bridge = null; api.available = false; api.enabled = false; return false;
      }
    }
  };
  window.RTSNative = api;
})();
