// When a device is forgotten, how long a push may be, and that a push nobody
// received is offered again.
//   node --test "test/js/*.test.mjs"
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { deliver, fcmRequest, isDeadDevice } from '../../supabase/functions/push-admins/message.ts';

const fcmError = (errorCode, message = '') => JSON.stringify({
  error: { code: 400, status: 'INVALID_ARGUMENT', message, details: [{ errorCode }] },
});

test('a refused message does not cost the device its token', () => {
  assert.equal(isDeadDevice(400, fcmError('INVALID_ARGUMENT', 'Android message is too big')), false);
  assert.equal(isDeadDevice(500, ''), false);
  assert.equal(isDeadDevice(429, ''), false);
});

test('a device that is gone is forgotten', () => {
  assert.equal(isDeadDevice(404, ''), true);
  assert.equal(isDeadDevice(400, fcmError('UNREGISTERED')), true);
  assert.equal(
    isDeadDevice(400, fcmError('INVALID_ARGUMENT',
      'The registration token is not a valid FCM registration token')), true);
});

test('the longest announcement fits in the 4096 bytes FCM takes', () => {
  const m = fcmRequest({ token: 't'.repeat(200) }, 'ع'.repeat(300), '😀ن'.repeat(1000),
    { notification_id: 'x'.repeat(36), badge: '120' });
  assert.ok(new TextEncoder().encode(JSON.stringify(m)).length < 4096);
  const { body } = m.message.notification;
  assert.ok(body.endsWith('…'));
  assert.ok(!body.includes('\uFFFD') && body.isWellFormed());
});

test('a short text is sent as it is', () => {
  const m = fcmRequest({ token: 't' }, 'عنوان', 'نص قصير', {});
  assert.deepEqual(m.message.notification, { title: 'عنوان', body: 'نص قصير' });
});

const answers = (...list) => async () => {
  const next = list.shift();
  if (next instanceof Error) throw next;
  return next;
};
const ok = { ok: true, status: 200, reason: '' };
const down = { ok: false, status: 503, reason: '' };
const gone = { ok: false, status: 404, reason: '' };

test('nothing went out and it may work later: it fails, to be tried again', async () => {
  await assert.rejects(deliver(['a', 'b'], answers(down, new Error('network')), async () => {}));
});

test('one device got it: the others are not worth sending it twice', async () => {
  assert.equal(await deliver(['a', 'b'], answers(new Error('network'), ok), async () => {}), 1);
});

test('only dead devices: forgotten, and nothing to try again', async () => {
  const forgotten = [];
  assert.equal(await deliver(['a'], answers(gone), async (t) => forgotten.push(t)), 0);
  assert.deepEqual(forgotten, ['a']);
});
