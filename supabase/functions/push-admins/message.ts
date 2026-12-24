// What push-admins sends and how it reads the answers. Kept apart from
// index.ts so it can be tested (test/js/push_*.test.mjs).

// FCM refuses a message over 4096 bytes, and an Arabic letter is two of them.
// The whole text is in the app; the notification shows its start.
const MAX_TITLE_BYTES = 300;
const MAX_BODY_BYTES = 2000;

function shorten(text: string, maxBytes: number): string {
  const size = (s: string) => new TextEncoder().encode(s).length;
  if (size(text) <= maxBytes) return text;
  let out = '';
  let left = maxBytes - size('…');
  // By whole characters, so an emoji is never cut in half.
  for (const ch of text) {
    left -= size(ch);
    if (left < 0) break;
    out += ch;
  }
  return out.trimEnd() + '…';
}

// Whether FCM's answer means this device is gone. A 400 is usually about the
// message (too long, a bad field), so it counts only when FCM names the token.
export function isDeadDevice(status: number, reason: string): boolean {
  return status === 404 ||
    reason.includes('UNREGISTERED') ||
    (status === 400 && /registration token is not a valid/i.test(reason));
}

export type Answer = { ok: boolean; status: number; reason: string };

// Sends to every device and returns how many took it. One failing does not
// stop the others. When none took it and a later try may work, it throws, so
// the caller can leave the notification to be tried again.
export async function deliver(
  tokens: string[],
  send: (token: string) => Promise<Answer>,
  forget: (token: string) => Promise<unknown>,
): Promise<number> {
  let sent = 0;
  let later = '';
  for (const token of tokens) {
    let answer: Answer;
    try {
      answer = await send(token);
    } catch (e) {
      later = String(e);
      continue;
    }
    if (answer.ok) sent++;
    else if (isDeadDevice(answer.status, answer.reason)) await forget(token);
    else if (answer.status !== 400) later = `FCM ${answer.status}`;
  }
  if (sent === 0 && later) throw new Error(`push not sent: ${later}`);
  return sent;
}

// The body of one FCM send.
export function fcmRequest(
  target: Record<string, string>,
  title: string,
  body: string,
  data: Record<string, string>,
) {
  return {
    message: {
      ...target,
      notification: {
        title: shorten(title, MAX_TITLE_BYTES),
        body: shorten(body, MAX_BODY_BYTES),
      },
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
