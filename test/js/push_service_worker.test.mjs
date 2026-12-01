// The website's push service worker (web/firebase-messaging-sw.js).
//   node --test "test/js/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const SOURCE = readFileSync(
  new URL('../../web/firebase-messaging-sw.js', import.meta.url),
  'utf8',
);

const APPLE = 'https://web.push.apple.com/QOhB1';
const GOOGLE = 'https://fcm.googleapis.com/fcm/send/abc';
const HIDDEN = { url: 'https://app.test/', visibilityState: 'hidden' };
const VISIBLE = { url: 'https://app.test/', visibilityState: 'visible' };

const MESSAGE = {
  notification: { title: 'عنوان', body: 'نص' },
  data: { notification_id: 'n1', badge: '3' },
  fcmMessageId: 'm1',
};

// Runs the worker with a fake browser, delivers one push and returns what it
// did itself (the Firebase SDK is faked away).
async function push(payload, { endpoint = APPLE, windows = [], failShow = false } = {}) {
  const listeners = {};
  const shown = [];
  const badges = [];
  const self = {
    addEventListener(type, fn) {
      (listeners[type] ??= []).push(fn);
    },
    registration: {
      pushManager: {
        getSubscription: async () => (endpoint ? { endpoint } : null),
      },
      showNotification: async (title, options) => {
        if (failShow) throw new Error('refused');
        shown.push({ title, options });
      },
    },
    navigator: {
      setAppBadge: async (n) => badges.push(n),
      clearAppBadge: async () => badges.push(0),
    },
  };
  const messaging = () => ({});
  const store = {};
  const caches = {
    open: async () => ({
      match: async (k) => (store[k] ? { json: async () => JSON.parse(store[k]) } : undefined),
      put: async (k, r) => { store[k] = await r.text(); },
    }),
  };
  vm.runInNewContext(SOURCE, {
    self,
    caches,
    Response,
    clients: { matchAll: async () => windows },
    importScripts() {},
    firebase: { initializeApp() {}, messaging },
    URL,
  });

  const waiting = [];
  const event = {
    data: payload === null ? null : {
      json: () => (typeof payload === 'string' ? JSON.parse(payload) : payload),
    },
    waitUntil: (p) => waiting.push(p),
  };
  for (const fn of listeners.push ?? []) fn(event);
  await Promise.all(waiting);
  return { shown, badges, log: store['/__pushlog'] ? JSON.parse(store['/__pushlog']) : [] };
}

test('iPhone with the app counted as visible: the notification is shown', async () => {
  // Firebase only hands such a push to the page, and Safari then takes the
  // site's push permission away.
  const { shown } = await push(MESSAGE, { windows: [HIDDEN, VISIBLE] });
  assert.equal(shown.length, 1);
  assert.equal(shown[0].title, 'عنوان');
  assert.equal(shown[0].options.body, 'نص');
  // What the tap handler reads.
  assert.equal(shown[0].options.data.FCM_MSG.data.notification_id, 'n1');
});

test('app not visible: left to Firebase, so it is not shown twice', async () => {
  for (const windows of [[], [HIDDEN]]) {
    const { shown } = await push(MESSAGE, { windows });
    assert.equal(shown.length, 0);
  }
});

test('other browsers keep showing nothing while the app is open', async () => {
  for (const endpoint of [GOOGLE, null]) {
    const { shown } = await push(MESSAGE, { endpoint, windows: [VISIBLE] });
    assert.equal(shown.length, 0);
  }
});

test('a browser extension window does not count as the app', async () => {
  const { shown } = await push(MESSAGE, {
    windows: [{ url: 'chrome-extension://x/y', visibilityState: 'visible' }],
  });
  assert.equal(shown.length, 0);
});

test('nothing to show: no notification block, no data or unreadable data', async () => {
  for (const payload of [{ data: { badge: '1' } }, null, 'not json']) {
    const { shown } = await push(payload, { windows: [VISIBLE] });
    assert.equal(shown.length, 0);
  }
});

test('the unread count still goes on the app icon', async () => {
  const { badges } = await push(MESSAGE, { windows: [HIDDEN] });
  assert.deepEqual(badges, [3]);
});

test('every push is written to the log the diagnostics screen reads', async () => {
  const a = await push(MESSAGE, { windows: [VISIBLE] });
  assert.equal(a.log[0].result, 'shown-by-worker');
  assert.equal(a.log[0].apple, true);
  const b = await push(MESSAGE, { windows: [] });
  assert.equal(b.log[0].result, 'left-to-firebase');
  const c = await push({ data: { badge: '1' } }, { windows: [] });
  assert.equal(c.log[0].result, 'no-notification-block');
});

test('a refused notification is logged, and the push is not broken', async () => {
  const { log } = await push(MESSAGE, { windows: [VISIBLE], failShow: true });
  assert.match(log[0].result, /^show-failed/);
});
