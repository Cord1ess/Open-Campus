// Page boot helpers. Kept in a file of its own so the published page can run under
// a Content-Security-Policy without 'unsafe-inline' scripts.
(function () {
  // What the app keeps in sessionStorage must go when the student leaves. But browsers
  // bring it back with a tab that is reopened, by whoever sits there next. So it only
  // stays through a reload, or in a tab that the browser unloaded to save memory. This
  // runs before the app does.
  (function () {
    var KEY = 'oc_left', RELOAD = 30000, UNLOADED = 15 * 60000;
    var store, over = false;
    try { store = window.sessionStorage; } catch (e) { return; }

    function mark(how) {
      if (over) return;
      try { store.setItem(KEY, how + ':' + Date.now()); } catch (e) { store.clear(); }
    }

    var left = (store.getItem(KEY) || '').split(':'), ago = Date.now() - left[1];
    if (ago < 0) ago = NaN; // the clock was set back: nobody knows how long
    var visit = performance.getEntriesByType('navigation')[0];
    var reloaded = ago < 2000 || (ago < RELOAD && visit && visit.type === 'reload');
    // Safari on a phone doesn't tell that it unloaded the tab.
    var unloaded = left[0] === 'hidden' && ago < UNLOADED &&
      (document.wasDiscarded || matchMedia('(pointer: coarse)').matches);
    if (reloaded || unloaded) store.removeItem(KEY); else store.clear();

    if (document.visibilityState === 'hidden') mark('hidden');
    document.addEventListener('visibilitychange', function () {
      if (document.visibilityState === 'hidden') mark('hidden');
      else store.removeItem(KEY);
    });
    window.addEventListener('pagehide', function () { mark('closed'); });

    // Back to the page with everything still in memory: start over.
    window.addEventListener('pageshow', function (event) {
      if (!event.persisted) return;
      document.documentElement.hidden = true;
      over = true;
      store.clear();
      location.reload();
    });
  })();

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

  // For a tab that stays open: looks for an update when someone comes back to it, and
  // starts it once nobody has looked for a while. The session goes with the tab, so
  // the student stays signed in.
  var AWAY = 5 * 60000, BETWEEN_LOOKS = 30 * 60000;
  function keepCurrent(registration) {
    var timer, looked = Date.now();
    document.addEventListener('visibilitychange', function () {
      clearTimeout(timer);
      if (document.visibilityState === 'visible') {
        if (Date.now() - looked < BETWEEN_LOOKS) return;
        looked = Date.now();
        registration.update().catch(function () {});
        return;
      }
      timer = setTimeout(function () {
        if (!registration.waiting || document.visibilityState === 'visible') return;
        start(registration.waiting).then(function () { location.reload(); });
      }, AWAY);
    });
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
    // The engine that runs isn't always the one the page loaded ahead: without WebGL
    // it is CanvasKit.
    var canvasKit = !!window.flutterCanvasKit;
    var engine = performance.getEntriesByType('resource')
      .map(function (r) { return /\/(canvaskit\/.+)\.wasm$/.exec(r.name); })
      .filter(function (m) { return m && !/skwasm/.test(m[1]) === canvasKit; })[0];
    if (workers && engine) {
      workers.register('sw.js?' + engine[1]).then(keepCurrent).catch(function () {});
    }
  });
})();
