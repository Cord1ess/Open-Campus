// Page boot helpers. Kept in a file of its own so the published page can run under
// a Content-Security-Policy without 'unsafe-inline' scripts.
(function () {
  var workers = navigator.serviceWorker;
  var scope = document.baseURI;

  function ours(registration) { return registration.scope === scope; }

  // Resolves once an installed update is in charge, for the page to start over on it.
  function start(worker) {
    return new Promise(function (resolve) {
      workers.addEventListener('controllerchange', resolve);
      worker.postMessage('start');
    });
  }

  function forgetWorker() {
    return workers.getRegistrations()
      .then(function (all) {
        return Promise.all(all.filter(ours).map(function (r) { return r.unregister(); }));
      })
      .then(function () { return caches.delete('open-campus'); });
  }

  var started = false;
  if (workers) {
    workers.getRegistrations().then(function (all) {
      all.filter(ours).forEach(function (r) {
        var worker = r.active || r.waiting || r.installing;
        if (worker && !/\/sw\.js(\?|$)/.test(worker.scriptURL)) {
          r.unregister(); // Flutter's own, from an early version of this site
        } else if (r.waiting && !started) {
          start(r.waiting).then(function () { if (!started) location.reload(); });
        }
      });
    }).catch(function () {});

    // Should the files on the device ever fail to start, load the site without them.
    if (workers.controller) {
      setTimeout(function () {
        if (!started) forgetWorker().then(function () { location.reload(); });
      }, 30000);
    }
  }

  window.addEventListener('flutter-first-frame', function () {
    started = true;
    // No fade: the in-app splash is identical and already painted underneath.
    var el = document.getElementById('boot-loader');
    if (el) el.remove();

    // Only now, so that it never competes with the page itself. There is no sw.js
    // under `flutter run`.
    var engine = performance.getEntriesByType('resource')
      .map(function (r) { return /\/(canvaskit\/.+)\.wasm$/.exec(r.name); })
      .filter(Boolean)[0];
    if (workers && engine) {
      workers.register('sw.js?' + engine[1]).catch(function () {});
    }
  });
})();
