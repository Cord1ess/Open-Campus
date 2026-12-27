// Keeps the app's own files on the device, so it opens at once and without a
// connection. finish_web_build.py fills in FILES and publishes this as sw.js.
//
// An earlier worker could mix files of two versions, which left the page white. This
// one can't: a version is installed whole, every file checked against its hash, or not
// at all; until then the previous version stays complete. A file that didn't change is
// not downloaded again. boot.js starts a new version on the next visit, or while
// the tab is in the background.
//
// Other sites under the same address (cord1ess.github.io) could write to this cache, so
// code is checked again each time it is taken from it.
//
// Only the files listed here are touched. The server's answers never are.
//
// To take it out of use, publish a sw.js that only calls
// `self.registration.unregister()`.
'use strict';

const FILES = {/* path: hash */};
const CACHE = 'open-campus';

// The engine this browser uses, e.g. "canvaskit/skwasm"; the others are left out.
const engine = location.search.slice(1);
const code = engine.includes('skwasm') ? /^main\.dart\.(mjs|wasm)$/ : /^main\.dart\.js$/;
const needed = Object.keys(FILES).filter((path) =>
  path.startsWith('canvaskit/') ? path.replace(/\.\w+$/, '') === engine
    : path.startsWith('main.dart.') ? code.test(path) : true);

const keyOf = (path) => new URL(`${path}?hash=${FILES[path]}`, registration.scope).href;

async function download(path) {
  const get = (cache) => fetch(new URL(path, registration.scope), { integrity: FILES[path], cache });
  // What the browser kept from loading the page is mostly right.
  const response = await get('default').catch(() => get('reload'));
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  return response;
}

async function renew(path) {
  const response = await download(path);
  await (await caches.open(CACHE)).put(keyOf(path), response.clone());
  return response;
}

const isCode = (path) => /\.(html|js|mjs|wasm)$/.test(path);

async function kept(path) {
  const cache = await caches.open(CACHE);
  const response = await cache.match(keyOf(path));
  if (!response || !isCode(path)) return response;
  const hash = await crypto.subtle.digest('SHA-256', await response.clone().arrayBuffer());
  if (`sha256-${btoa(String.fromCharCode(...new Uint8Array(hash)))}` === FILES[path]) return response;
  await cache.delete(keyOf(path));
}

self.addEventListener('install', (event) => event.waitUntil((async () => {
  await Promise.all(needed.map(async (path) => await kept(path) ?? renew(path)));
})()));

self.addEventListener('activate', (event) => event.waitUntil((async () => {
  const cache = await caches.open(CACHE);
  const keep = new Set(needed.map(keyOf));
  await Promise.all((await cache.keys())
    .filter((request) => !keep.has(request.url)).map((request) => cache.delete(request)));
})()));

self.addEventListener('message', (event) => {
  if (event.data === 'start') self.skipWaiting();
});

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== 'GET' || !url.href.startsWith(registration.scope)) return;
  const path = url.href.slice(registration.scope.length).split(/[?#]/)[0] || 'index.html';
  if (!needed.includes(path)) return;
  event.respondWith(kept(path)
    .then((response) => response ?? renew(path))
    .catch(() => fetch(event.request)));
});
