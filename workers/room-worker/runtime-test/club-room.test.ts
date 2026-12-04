import { env } from 'cloudflare:workers';
import { runInDurableObject } from 'cloudflare:test';
import { expect, test } from 'vitest';
import { adoptingEngineResponse } from '../src/authoritative-engine';
import { createInitialRoom, type RoomState } from '../src/room-state';
import { commandIdentity } from '../src/command-contract';
import { monthKey } from '../src/club-state';

const bindings = env as unknown as { ROOMS: DurableObjectNamespace; CLUB: DurableObjectNamespace };
const tableID = '00000000-0000-0000-0000-000000000099';
const peers = ['north','east','south'].map(id => ({ playerID: { rawValue: id }, accountID: `apple:${id}`, provider: 'apple' as const, displayName: id }));
const engineResponse = (sequence: number) => ({ engineVersion: 'preferans-1', state: `private-${sequence}`, sequence,
  botPending: false, status: sequence ? 'playing' as const : 'lobby' as const, dealNumber: 1, phase: 'bidding',
  projections: peers.map(peer => ({ tableID, sequence, viewer: peer.playerID, projection: { viewer: peer.playerID } })) });
const command = (sequence = 0) => ({ schemaVersion: 4, tableID, actor: peers[0].playerID,
  action: { bid: { player: peers[0].playerID, call: { pass: {} } } }, clientNonce: crypto.randomUUID(), baseHostSequence: sequence });
function initial() {
  return adoptingEngineResponse(createInitialRoom({ roomCode: 'CLUBROOM', localPeer: peers[0], seats: peers, maxPlayers: 3, rules: {}, match: {} }), engineResponse(0));
}
async function fixture(run: (roomStub: DurableObjectStub, ledgerStub: DurableObjectStub) => Promise<void>) {
  const roomStub = bindings.ROOMS.get(bindings.ROOMS.newUniqueId());
  const ledgerStub = bindings.CLUB.get(bindings.CLUB.newUniqueId());
  const roomID = roomStub.id.toString();
  const ledgerID = ledgerStub.id.toString();
  await runInDurableObject(roomStub, async (instance: any, state) => {
    await state.storage.put('room', initial());
    const namespace = instance.env.CLUB;
    instance.env = { ...instance.env, CLUB_ENABLED: 'true', CLUB_ENFORCE_QUOTA: 'true',
      CLUB: { idFromName: () => namespace.idFromString(ledgerID), get: (id: DurableObjectId) => namespace.get(id) } };
    instance.engine = () => ({ fetch: async (_path: string, body: any) => Response.json(engineResponse(body.baseSequence + 1)) });
  });
  await runInDurableObject(ledgerStub, async (instance: any) => {
    const namespace = instance.env.ROOMS;
    instance.env = { ...instance.env, ROOMS: { idFromName: () => namespace.idFromString(roomID), get: (id: DurableObjectId) => namespace.get(id) } };
  });
  try { await run(roomStub, ledgerStub); }
  finally {
    for (const stub of [roomStub, ledgerStub]) await runInDurableObject(stub, async (_instance, state) => { await state.storage.deleteAlarm(); });
  }
}

test('first durable deal charges once; later actions and duplicate receipts do not', async () => {
  await fixture(async (roomStub, ledgerStub) => {
    await runInDurableObject(roomStub, async (instance: any, state) => {
      const first = command();
      let room = await state.storage.get<RoomState>('room');
      await instance.relayWireMessage(room, room!.peers[0], { message: { clientAction: { _0: first } } });
      room = await state.storage.get<RoomState>('room');
      expect(room!.clubAdmissionID).toBe(tableID);
      await instance.relayWireMessage(room, room!.peers[0], { message: { clientAction: { _0: first } } });
      await instance.relayWireMessage(room, room!.peers[0], { message: { clientAction: { _0: command(1) } } });
    });
    await runInDurableObject(ledgerStub, async (_instance, state) => {
      for (const peer of peers) expect(await state.storage.get(`usage:${monthKey()}:${peer.accountID}`)).toBe(1);
      expect((await state.storage.get<any>(`admission:${tableID}`)).status).toBe('committed');
    });
  });
});
test('checkout can be enabled without enforcing a quota or recording table usage', async () => {
  await fixture(async (roomStub, ledgerStub) => {
    const usageKey = `usage:${monthKey()}:apple:east`;
    await runInDurableObject(ledgerStub, async (_instance, state) => { await state.storage.put(usageKey, 5); });
    await runInDurableObject(roomStub, async (instance: any, state) => {
      instance.env = { ...instance.env, CLUB_ENFORCE_QUOTA: 'false' };
      const room = await state.storage.get<RoomState>('room');
      await instance.relayWireMessage(room, room!.peers[0], { message: { clientAction: { _0: command() } } });
      const started = await state.storage.get<RoomState>('room');
      expect(started?.status).toBe('playing');
      expect(started?.clubAdmissionID).toBeUndefined();
    });
    await runInDurableObject(ledgerStub, async (_instance, state) => {
      expect(await state.storage.get(usageKey)).toBe(5);
      expect(await state.storage.get(`admission:${tableID}`)).toBeUndefined();
      expect(await state.storage.get(`usage:${monthKey()}:apple:north`)).toBeUndefined();
    });
  });
});
test('exhausted participant prevents the first deal without consuming anyone else’s entry', async () => {
  await fixture(async (roomStub, ledgerStub) => {
    await runInDurableObject(ledgerStub, async (_instance, state) => { await state.storage.put(`usage:${monthKey()}:apple:east`, 5); });
    await runInDurableObject(roomStub, async (instance: any, state) => {
      const room = await state.storage.get<RoomState>('room');
      const cmd = command();
      await instance.relayWireMessage(room, room!.peers[0], { message: { clientAction: { _0: cmd } } });
      const key = await commandIdentity(peers[0].accountID, cmd);
      expect((await state.storage.get<any>(key.key)).receipt.code).toBe('online_quota_exhausted');
      expect((await state.storage.get<RoomState>('room'))!.status).toBe('lobby');
    });
    await runInDurableObject(ledgerStub, async (_instance, state) => {
      expect(await state.storage.get(`usage:${monthKey()}:apple:north`)).toBeUndefined();
    });
  });
});
for (const durable of [false, true]) test(`uncertain room commit is recovered from durable state (committed=${durable})`, async () => {
  await fixture(async (roomStub, ledgerStub) => {
    await runInDurableObject(roomStub, async (instance: any, state) => {
      const original = instance.commitRoom.bind(instance);
      instance.commitRoom = async (...args: unknown[]) => {
        if (durable) await original(...args);
        throw new Error('lost storage acknowledgment');
      };
      const room = await state.storage.get<RoomState>('room');
      await expect(instance.relayWireMessage(room, room!.peers[0], { message: { clientAction: { _0: command() } } })).rejects.toThrow();
    });
    await runInDurableObject(ledgerStub, async (instance: any, state) => {
      await instance.alarm();
      for (const peer of peers) expect(await state.storage.get(`usage:${monthKey()}:${peer.accountID}`)).toBe(durable ? 1 : 0);
    });
  });
});
