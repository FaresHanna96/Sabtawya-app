// Shows background push notifications (app closed or tab hidden).
importScripts('https://www.gstatic.com/firebasejs/10.12.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyASmWEC8FPkfXLRt1VLX4gj4mcRdOrE114',
  appId: '1:202734221696:web:ca324a1126e9e55d7b6965',
  messagingSenderId: '202734221696',
  projectId: 'sabtawya-a4907',
});

// A tap opens what the notification is about: an open app is told through a
// message, a closed one is opened at /?n=<id>. Added before
// firebase.messaging(), so its own click handling does not also run.
self.addEventListener('notificationclick', function (event) {
  event.stopImmediatePropagation();
  event.notification.close();
  const fcm = event.notification.data && event.notification.data.FCM_MSG;
  const data = (fcm && fcm.data) || {};
  const url = data.notification_id
    ? '/?n=' + encodeURIComponent(data.notification_id)
    : '/';
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (list) {
      // The app itself, not the download or statistics pages.
      const app = list.find(function (c) {
        const path = new URL(c.url).pathname;
        return path === '/' || path === '/index.html';
      });
      if (!app) return clients.openWindow(url);
      const tap = Object.assign({}, data, {
        title: fcm && fcm.notification && fcm.notification.title,
        body: fcm && fcm.notification && fcm.notification.body,
      });
      app.postMessage({ sabtawyaTap: tap });
      return app.focus();
    }),
  );
});

// Messages carry a `notification` block, so Firebase displays them, except
// while it finds the app visible: then it only tells the page (see below).
firebase.messaging();

// Safari allows no push without a notification: after a few it takes the
// site's permission away, and nothing arrives any more, locked or not. So on
// Apple's push service the ones Firebase keeps quiet are shown here.
self.addEventListener('push', function (event) {
  let payload = null;
  try {
    payload = event.data ? event.data.json() : null;
  } catch (e) {
    return;
  }
  const notification = payload && payload.notification;
  if (!notification) {
    event.waitUntil(logPush({ result: 'no-notification-block' }));
    return;
  }
  event.waitUntil(
    Promise.all([
      self.registration.pushManager.getSubscription(),
      clients.matchAll({ type: 'window', includeUncontrolled: true }),
    ]).then(function (found) {
      const subscription = found[0];
      const apple = !!subscription &&
        new URL(subscription.endpoint).hostname.endsWith('.push.apple.com');
      // The same test Firebase makes, so a push is never shown twice.
      const quiet = found[1].some(function (c) {
        return c.visibilityState === 'visible' &&
          !c.url.startsWith('chrome-extension://');
      });
      const entry = { apple: apple, windows: found[1].length, visible: quiet };
      if (!apple || !quiet) {
        // Firebase decides: it shows the notification unless a window is
        // visible.
        entry.result = quiet ? 'left-to-page' : 'left-to-firebase';
        return logPush(entry);
      }
      return self.registration.showNotification(notification.title || '', {
        body: notification.body,
        // What the tap handler above reads.
        data: { FCM_MSG: payload },
      }).then(
        function () {
          entry.result = 'shown-by-worker';
          return logPush(entry);
        },
        function (error) {
          entry.result = 'show-failed: ' + error;
          return logPush(entry);
        },
      );
    }),
  );
});

// The last pushes this worker saw, kept for «تشخيص الإشعارات» in the settings:
// what happened to a notification on an iPhone cannot be read from anywhere
// else. Never breaks a push.
const PUSH_LOG = 'sabtawya-pushlog';
const PUSH_LOG_KEY = '/__pushlog';
const PUSH_LOG_SIZE = 10;

function logPush(entry) {
  entry.at = new Date().toISOString();
  if (typeof caches === 'undefined') return Promise.resolve();
  return caches.open(PUSH_LOG).then(function (cache) {
    return cache.match(PUSH_LOG_KEY).then(function (saved) {
      return (saved ? saved.json() : Promise.resolve([])).catch(function () {
        return [];
      });
    }).then(function (list) {
      list.unshift(entry);
      return cache.put(PUSH_LOG_KEY, new Response(
        JSON.stringify(list.slice(0, PUSH_LOG_SIZE)),
      ));
    });
  }).catch(function () {});
}

// Puts the unread count (sent with the push) on the home-screen icon, also
// while the app is closed. Ignored where the Badging API does not exist.
self.addEventListener('push', function (event) {
  try {
    const payload = event.data ? event.data.json() : null;
    const badge = parseInt((payload && payload.data && payload.data.badge) || '', 10);
    if (!isNaN(badge) && self.navigator && self.navigator.setAppBadge) {
      event.waitUntil(
        badge > 0 ? self.navigator.setAppBadge(badge) : self.navigator.clearAppBadge(),
      );
    }
  } catch (e) {
    // A badge is a nicety; never break the notification.
  }
});
