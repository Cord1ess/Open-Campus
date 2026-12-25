// Page boot helpers. Kept in a file of its own (not inline) so the published
// page can run under a Content-Security-Policy without 'unsafe-inline' scripts.

// Self-heal returning visitors: a previous deploy registered a service worker
// that can leave a stuck white screen by serving stale, hash-mismatched assets.
// We no longer register one (see flutter_bootstrap.js), but a cached one lingers
// until it is unregistered. Harmless when none exist.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then(function (regs) {
    regs.forEach(function (r) { r.unregister(); });
  }).catch(function () {});
}

// Remove the boot loader the instant Flutter paints its first frame. No fade: the
// in-app splash is identical and already painted underneath.
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('boot-loader');
  if (el) el.remove();
});
