import { env } from 'cloudflare:workers';
import { runInDurableObject } from 'cloudflare:test';
import { expect, test } from 'vitest';
import { monthKey } from '../src/club-state';

const bindings = env as unknown as { CLUB: DurableObjectNamespace };
const accounts = ['apple:alice', 'apple:bob', 'apple:carol'];
const stub = () => bindings.CLUB.get(bindings.CLUB.newUniqueId());
const request = (path: string, body: object) => new Request(`https://club${path}`, { method: 'POST', body: JSON.stringify(body) });
const admission = (tableID: string) => ({ tableID, roomCode: 'CLUB123', accountIDs: accounts });

test('concurrent admissions cannot spend the fifth entry twice, and a failed roster charges nobody', async () => {
  const ledger = stub();
  await runInDurableObject(ledger, async (_instance, state) => {
    await state.storage.put(`usage:${monthKey()}:apple:alice`, 4);
  });
  const results = await Promise.all(['first', 'second'].map(id => ledger.fetch(request('/admit', admission(id)))));
  expect(results.map(x => x.status).sort()).toEqual([200, 403]);
  await runInDurableObject(ledger, async (_instance, state) => {
    for (const id of accounts) expect(await state.storage.get(`usage:${monthKey()}:${id}`)).toBe(id === 'apple:alice' ? 5 : 1);
    await state.storage.deleteAlarm();
  });
});
test('retries, settlement and later deal reconnects consume only one entry', async () => {
  const ledger = stub();
  for (let i = 0; i < 3; i++) expect((await ledger.fetch(request('/admit', admission('one')))).status).toBe(200);
  await ledger.fetch(request('/settle', admission('one')));
  await ledger.fetch(request('/release', admission('one'))); // A committed game cannot be refunded by retry.
  await ledger.fetch(request('/admit', admission('one')));
  await runInDurableObject(ledger, async (_instance, state) => {
    for (const id of accounts) expect(await state.storage.get(`usage:${monthKey()}:${id}`)).toBe(1);
    expect((await state.storage.get<any>('admission:one')).status).toBe('committed');
    await state.storage.deleteAlarm();
  });
});
test('a reservation for an uncommitted first deal is refunded exactly once', async () => {
  const ledger = stub();
  await ledger.fetch(request('/admit', admission('one')));
  for (let i = 0; i < 2; i++) await ledger.fetch(request('/release', admission('one')));
  await runInDurableObject(ledger, async (_instance, state) => {
    for (const id of accounts) expect(await state.storage.get(`usage:${monthKey()}:${id}`)).toBe(0);
    await state.storage.deleteAlarm();
  });
});
test('non-host subscriber sponsors even exhausted accounts and guests', async () => {
  const ledger = stub();
  await runInDurableObject(ledger, async (instance: any, state) => {
    instance.subscription = async (id: string) => ({ active: id === 'apple:carol' });
    for (const id of accounts) await state.storage.put(`usage:${monthKey()}:${id}`, 5);
  });
  const result = await ledger.fetch(request('/admit', { ...admission('sponsored'), accountIDs: [...accounts, 'guest:friend'] }));
  expect(result.status).toBe(200);
  expect((await result.json() as any).chargedAccountIDs).toEqual([]);
  await runInDurableObject(ledger, async (_instance, state) => {
    for (const id of accounts) expect(await state.storage.get(`usage:${monthKey()}:${id}`)).toBe(5);
    await state.storage.deleteAlarm();
  });
});
test('account deletion removes subscription, monthly usage, and identity in admissions', async () => {
  const ledger = stub();
  await ledger.fetch(request('/admit', admission('one')));
  await ledger.fetch(request('/delete-account', { accountID: accounts[0] }));
  await runInDurableObject(ledger, async (_instance, state) => {
    expect(await state.storage.get(`usage:${monthKey()}:${accounts[0]}`)).toBeUndefined();
    const stored = await state.storage.get<any>('admission:one');
    expect(stored.accountIDs).not.toContain(accounts[0]);
    expect(stored.chargedAccountIDs).not.toContain(accounts[0]);
    await state.storage.deleteAlarm();
  });
});
test('unfinished reservation recovery settles a committed room and refunds an unstarted one', async () => {
  const ledger = stub();
  await ledger.fetch(request('/admit', admission('started')));
  await ledger.fetch(request('/admit', { ...admission('unstarted'), roomCode: 'OTHER' }));
  await runInDurableObject(ledger, async (instance: any, state) => {
    instance.env = { ...instance.env, ROOMS: { idFromName: (name: string) => name,
      get: (name: string) => ({ fetch: async () => Response.json({ tableID: name === 'CLUB123' ? 'started' : 'unstarted', started: name === 'CLUB123' }) }) } };
    await instance.alarm();
    expect((await state.storage.get<any>('admission:started')).status).toBe('committed');
    expect(await state.storage.get('admission:unstarted')).toBeUndefined();
    for (const id of accounts) expect(await state.storage.get(`usage:${monthKey()}:${id}`)).toBe(1);
    await state.storage.deleteAlarm();
  });
});
