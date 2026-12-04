import { test } from 'node:test';
import assert from 'node:assert/strict';
import { appAccountToken, monthKey, nextMonth, planAdmission } from '../src/club-state.ts';
import { checkAppleClub } from '../src/club-apple.ts';

const ids = ['apple:a', 'apple:b', 'apple:c'];
test('five pulkas, not hands; everyone must have an entry without a sponsor', () => {
  assert.deepEqual(planAdmission('table', 'CODE', ids, { 'apple:a': 4 }, new Set()).chargedAccountIDs, ids);
  assert.throws(() => planAdmission('table', 'CODE', ids, { 'apple:c': 5 }, new Set()), /five free/);
});
test('any seated subscriber covers the entire table, including exhausted guests', () => {
  const result = planAdmission('table', 'CODE', [...ids, 'guest:g'], { 'apple:a': 5 }, new Set(['apple:c']));
  assert.equal(result.sponsorAccountID, 'apple:c');
  assert.deepEqual(result.chargedAccountIDs, []);
  assert.throws(() => planAdmission('table', 'CODE', ids, { 'apple:a': 5 }, new Set(['apple:outsider'])), /five free/);
});
test('guest re-registration does not manufacture more monthly free entries', () => {
  assert.throws(() => planAdmission('table', 'CODE', ['guest:one'], {}, new Set()), /Sign in with Apple/);
});
test('months and reset dates use UTC, including December rollover', () => {
  const now = new Date('2026-12-31T23:59:59Z');
  assert.equal(monthKey(now), '2026-12');
  assert.equal(nextMonth(now), '2027-01-01T00:00:00.000Z');
  assert.equal(planAdmission('t', 'C', ids, {}, new Set(), now).month, '2026-12');
});
test('purchase account UUID is stable across reinstall and different between users', async () => {
  assert.equal(await appAccountToken(ids[0]), await appAccountToken(ids[0]));
  assert.notEqual(await appAccountToken(ids[0]), await appAccountToken(ids[1]));
  assert.match(await appAccountToken(ids[0]), /^[a-f0-9]{8}-[a-f0-9]{4}-5[a-f0-9]{3}-a[a-f0-9]{3}-[a-f0-9]{12}$/);
});

const now = new Date('2026-10-18T12:00:00Z');
const jws = (payload: unknown) => `header.${Buffer.from(JSON.stringify(payload)).toString('base64url')}.signature`;
async function verification(status: number, transaction: object = {}, renewal: object = {}, accountID = ids[0],
    environment: 'Production' | 'Sandbox' = 'Production', redirected = false) {
  const pair = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const privateKey = Buffer.from(await crypto.subtle.exportKey('pkcs8', pair.privateKey)).toString('base64');
  const config = { CLUB_APPLE_ISSUER_ID: 'issuer', CLUB_APPLE_KEY_ID: 'key', CLUB_APPLE_PRIVATE_KEY: privateKey,
    CLUB_STORE_ENVIRONMENT: environment };
  const payload = { bundleId: 'com.mixandmatch.preferans', productId: 'com.mixandmatch.preferans.club.monthly',
    appAccountToken: await appAccountToken(ids[0]), environment, originalTransactionId: '123',
    expiresDate: now.getTime() + 3600_000, ...transaction };
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    const host = environment === 'Sandbox' ? 'api.storekit-sandbox.apple.com' : 'api.storekit.apple.com';
    assert.equal(String(url), `https://${host}/inApps/v1/subscriptions/123`);
    assert.equal(init?.redirect, 'manual');
    assert.match(String((init!.headers as Record<string,string>).authorization), /^Bearer [^.]+\.[^.]+\.[^.]+$/);
    if (redirected) return Response.redirect('https://example.invalid/', 302);
    return Response.json({ data: [{ lastTransactions: [{ status, signedTransactionInfo: jws(payload), signedRenewalInfo: jws(renewal) }] }] });
  }) as typeof fetch;
  return checkAppleClub(config, accountID, { originalTransactionID: '123', environment }, fetcher, now);
}
test('Apple subscription: active and grace are allowed; expired, retry and revocation are not', async () => {
  assert.equal((await verification(1)).active, true);
  assert.equal((await verification(4, { expiresDate: 0 }, { gracePeriodExpiresDate: now.getTime() + 1000 })).active, true);
  for (const state of [2, 3, 5]) assert.equal((await verification(state)).active, false);
  assert.equal((await verification(1, { revocationDate: now.getTime() - 1 })).active, false);
  assert.equal((await verification(1, { expiresDate: now.getTime() - 1 })).active, false);
  assert.equal((await verification(4, {}, { gracePeriodExpiresDate: 0 })).active, false);
});
test('receipt replay on another account and another product/app is rejected', async () => {
  await assert.rejects(verification(1, {}, {}, ids[1]), /another Preferans account/);
  await assert.rejects(verification(1, { bundleId: 'other.app' }), /another Preferans account/);
  await assert.rejects(verification(1, { productId: 'other.product' }), /another Preferans account/);
  await assert.rejects(verification(1, { originalTransactionId: '456' }), /another Preferans account/);
});
test('Sandbox verifies the same purchase on restore and rejects mismatched store environments', async () => {
  const bought = await verification(1, {}, {}, ids[0], 'Sandbox');
  const restored = await verification(1, {}, {}, ids[0], 'Sandbox');
  assert.equal(bought.active, true);
  assert.deepEqual(restored, bought);
  await assert.rejects(verification(1, { environment: 'Production' }, {}, ids[0], 'Sandbox'), /another Preferans account/);
});
test('Apple billing redirects are not followed or accepted', async () => {
  await assert.rejects(verification(1, {}, {}, ids[0], 'Sandbox', true), /Apple could not verify/);
});
test('Sandbox purchases and invalid transaction IDs are refused before any Apple request', async () => {
  await assert.rejects(checkAppleClub({}, ids[0], { originalTransactionID: '123', environment: 'Sandbox' }), /another store environment/);
  await assert.rejects(checkAppleClub({ CLUB_STORE_ENVIRONMENT: 'Sandbox' }, ids[0], { originalTransactionID: '123', environment: 'Production' }), /another store environment/);
  await assert.rejects(checkAppleClub({}, ids[0], { originalTransactionID: '../other', environment: 'Production' }), /Invalid Apple transaction/);
});
