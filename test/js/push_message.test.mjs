// What the push-admins edge function sends to FCM.
//   node --test "test/js/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { fcmRequest } from '../../supabase/functions/push-admins/message.ts';

const send = (data) => fcmRequest({ token: 't' }, 'عنوان', 'نص', data).message;

test('web pushes are urgent, so a locked iPhone is woken for them', () => {
  // Without it the push is "normal", which Apple may hold back to save power.
  assert.equal(send({}).webpush.headers.Urgency, 'high');
});

test('the message keeps its target, text, data and tap link', () => {
  const m = send({ notification_id: 'n1', badge: '2' });
  assert.equal(m.token, 't');
  assert.deepEqual(m.notification, { title: 'عنوان', body: 'نص' });
  assert.deepEqual(m.data, { notification_id: 'n1', badge: '2' });
  assert.equal(m.webpush.fcm_options.link, '/?n=n1');
  assert.equal(send({}).webpush.fcm_options.link, '/');
});

test('an installation ID is sent in its own field', () => {
  const { message } = fcmRequest({ fid: 'f' }, 't', 'b', {});
  assert.equal(message.fid, 'f');
  assert.equal('token' in message, false);
});
