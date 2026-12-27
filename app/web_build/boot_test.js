// When a tab may keep the student's session (web/boot.js). Run: node --test app/web_build
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, '../web/boot.js'), 'utf8');
const SECOND = 1000, MINUTE = 60 * SECOND, NOW = 1e12;

// Opens the page in a tab that was left `ago` ms before; true if the session is kept.
function keeps({ how, ago, type = 'navigate', phone = false, discarded = false }) {
  const kept = new Map([['token', 'x']]);
  if (how) kept.set('oc_left', how + ':' + (NOW - ago));
  const sessionStorage = {
    getItem: (k) => kept.get(k) ?? null,
    setItem: (k, v) => kept.set(k, v),
    removeItem: (k) => kept.delete(k),
    clear: () => kept.clear(),
  };
  vm.runInNewContext(source, {
    window: { sessionStorage, addEventListener() {} },
    document: {
      visibilityState: 'visible', wasDiscarded: discarded, baseURI: 'https://x/',
      addEventListener() {},
    },
    navigator: {},
    performance: { getEntriesByType: () => [{ type }] },
    matchMedia: () => ({ matches: phone }),
    Date: class extends Date { static now() { return NOW; } },
    setTimeout() {},
  });
  return kept.has('token');
}

test('a reload keeps the session', () => {
  assert(keeps({ how: 'closed', ago: SECOND, type: 'reload' }));
  assert(keeps({ how: 'closed', ago: 20 * SECOND, type: 'reload' }));
});

test('a tab the browser unloaded keeps it for a while', () => {
  assert(keeps({ how: 'hidden', ago: 5 * MINUTE, discarded: true }));
  assert(keeps({ how: 'hidden', ago: 5 * MINUTE, phone: true }));
  assert(!keeps({ how: 'hidden', ago: 16 * MINUTE, phone: true }));
});

test('a tab that is reopened or returned to does not', () => {
  assert(!keeps({ how: 'closed', ago: 10 * SECOND, type: 'back_forward' }));
  assert(!keeps({ how: 'closed', ago: MINUTE, type: 'reload' }));
  assert(!keeps({ how: 'closed', ago: 5 * MINUTE, phone: true }));
  assert(!keeps({ how: 'hidden', ago: 5 * MINUTE }));
  assert(!keeps({})); // a copy of a tab, or after a crash
});

test('nor does one from "the future": the clock was set back', () => {
  for (const type of ['navigate', 'back_forward', 'reload']) {
    assert(!keeps({ how: 'closed', ago: -20 * MINUTE, type }));
    assert(!keeps({ how: 'hidden', ago: -20 * MINUTE, type, phone: true }));
  }
});
