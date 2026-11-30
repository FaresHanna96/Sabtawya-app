// The body of one FCM send. Kept apart from index.ts so it can be tested
// (test/js/push_message.test.mjs).
export function fcmRequest(
  target: Record<string, string>,
  title: string,
  body: string,
  data: Record<string, string>,
) {
  return {
    message: {
      ...target,
      notification: { title, body },
      // What a tap opens, and the unread count the service worker shows on
      // the app icon.
      data,
      webpush: {
        // A web push is "normal" unless said otherwise, and Apple may then
        // hold it back from a locked iPhone to save power.
        headers: { Urgency: 'high' },
        fcm_options: {
          link: data.notification_id ? `/?n=${data.notification_id}` : '/',
        },
      },
    },
  };
}
