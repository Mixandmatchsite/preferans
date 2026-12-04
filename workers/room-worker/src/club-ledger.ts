import { AccountStateError } from './account-state.ts';
import { checkAppleClub, type ClubAppleConfig } from './club-apple.ts';
import { appAccountToken, CLUB_PRODUCT_ID, FREE_PULKAS, monthKey, nextMonth, planAdmission, type ClubAdmission, type ClubEntitlement } from './club-state.ts';

export interface ClubEnv extends ClubAppleConfig {
  CLUB?: DurableObjectNamespace;
  CLUB_ENABLED?: string;
  CLUB_ENFORCE_QUOTA?: string;
  ROOMS: DurableObjectNamespace;
}
export function clubEnabled(env: ClubEnv): boolean { return env.CLUB_ENABLED === 'true'; }
export function clubEnforcesQuota(env: ClubEnv): boolean {
  return clubEnabled(env) && env.CLUB_ENFORCE_QUOTA === 'true';
}
export async function clubRequest(env: ClubEnv, path: string, body: unknown): Promise<unknown> {
  if (!env.CLUB) throw new AccountStateError('club_unavailable', 'Online access verification is temporarily unavailable.', 503);
  const response = await env.CLUB.get(env.CLUB.idFromName('club-v1')).fetch(`https://club${path}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body)
  });
  const result = await response.json() as { error?: string; code?: string };
  if (!response.ok) throw new AccountStateError(result.code ?? 'club_unavailable', result.error ?? 'Online access verification failed.', response.status);
  return result;
}

// One durable transaction boundary covers every seat in a table. A player
// cannot spend their fifth free entry simultaneously in two different rooms.
export class ClubLedger {
  private queue: Promise<unknown> = Promise.resolve();
  constructor(private ctx: DurableObjectState, private env: ClubEnv) {}
  private serial<T>(fn: () => Promise<T>): Promise<T> {
    const result = this.queue.then(fn);
    this.queue = result.catch(() => {});
    return result;
  }
  fetch(request: Request): Promise<Response> {
    return this.serial(async () => {
      try {
        const body = await request.json() as any;
        const path = new URL(request.url).pathname;
        if (path === '/status' || path === '/verify') {
          const accountID = String(body.accountID);
          if (!/^(apple|guest):.+/.test(accountID)) throw new AccountStateError('invalid_account', 'Sign in again.', 401);
          let entitlement: { active: boolean; expiresAt?: string };
          if (path === '/verify') {
            if (!accountID.startsWith('apple:')) throw new AccountStateError('club_sign_in_required', 'Sign in with Apple before subscribing.', 403);
            const purchase: ClubEntitlement = { originalTransactionID: String(body.transactionID), environment: body.environment };
            entitlement = await checkAppleClub(this.env, accountID, purchase);
            const key = `subscription:${accountID}`;
            const saved = await this.ctx.storage.get<ClubEntitlement>(key);
            if (entitlement.active || !saved || saved.originalTransactionID === purchase.originalTransactionID) {
              await this.ctx.storage.put(key, purchase);
            } else {
              entitlement = await this.subscription(accountID);
            }
          } else { entitlement = await this.subscription(accountID); }
          const now = new Date();
          const used = await this.ctx.storage.get<number>(`usage:${monthKey(now)}:${accountID}`) ?? 0;
          return Response.json({ enabled: true, productID: CLUB_PRODUCT_ID, quotaEnforced: clubEnforcesQuota(this.env),
            purchasesAvailable: Boolean(this.env.CLUB_APPLE_ISSUER_ID && this.env.CLUB_APPLE_KEY_ID && this.env.CLUB_APPLE_PRIVATE_KEY),
            appAccountToken: await appAccountToken(accountID), isSubscribed: entitlement.active,
            expiresAt: entitlement.expiresAt ?? null, freeLimit: FREE_PULKAS,
            freeRemaining: accountID.startsWith('apple:') ? Math.max(0, FREE_PULKAS - used) : 0,
            resetsAt: nextMonth(now), requiresAppleSignIn: !accountID.startsWith('apple:') });
        }
        if (path === '/admit') {
          const key = `admission:${body.tableID}`;
          const old = await this.ctx.storage.get<ClubAdmission>(key);
          if (old) {
            if (old.roomCode !== body.roomCode || old.accountIDs.join('|') !== [...new Set<string>(body.accountIDs)].sort().join('|')) {
              throw new AccountStateError('club_roster_changed', 'The table roster changed. Try again.', 409);
            }
            const refreshed = { ...old, revision: crypto.randomUUID() };
            await this.ctx.storage.setAlarm(Date.now() + 60_000);
            await this.ctx.storage.put(key, refreshed);
            return Response.json(refreshed);
          }
          const ids = [...new Set<string>(body.accountIDs)];
          const now = new Date();
          const subscribers = new Set<string>();
          const usage: Record<string, number> = {};
          for (const id of ids) {
            if ((await this.subscription(id)).active) subscribers.add(id);
            usage[id] = await this.ctx.storage.get<number>(`usage:${monthKey(now)}:${id}`) ?? 0;
          }
          const admission = planAdmission(body.tableID, body.roomCode, ids, usage, subscribers, now);
          await this.ctx.storage.setAlarm(Date.now() + 60_000);
          await this.ctx.storage.transaction(async tx => {
            await tx.put(key, admission);
            for (const id of admission.chargedAccountIDs) await tx.put(`usage:${admission.month}:${id}`, (usage[id] ?? 0) + 1);
          });
          return Response.json(admission);
        }
        if (path === '/settle' || path === '/release') {
          const key = `admission:${body.tableID}`;
          const admission = await this.ctx.storage.get<ClubAdmission>(key);
          if (admission && admission.roomCode === body.roomCode) await this.resolve(admission, path === '/settle');
          return Response.json({ ok: true });
        }
        if (path === '/delete-account') {
          const accountID = String(body.accountID);
          await this.ctx.storage.delete(`subscription:${accountID}`);
          for (const [key] of await this.ctx.storage.list({ prefix: 'usage:' })) {
            if (key.endsWith(`:${accountID}`)) await this.ctx.storage.delete(key);
          }
          for (const [key, admission] of await this.ctx.storage.list<ClubAdmission>({ prefix: 'admission:' })) {
            if (!admission.accountIDs.includes(accountID)) continue;
            await this.ctx.storage.put(key, { ...admission, accountIDs: admission.accountIDs.filter(id => id !== accountID),
              chargedAccountIDs: admission.chargedAccountIDs.filter(id => id !== accountID),
              sponsorAccountID: admission.sponsorAccountID === accountID ? undefined : admission.sponsorAccountID });
          }
          return Response.json({ ok: true });
        }
        return Response.json({ error: 'Not found.' }, { status: 404 });
      } catch (error: any) {
        return Response.json({ error: error.message ?? 'Billing unavailable.', code: error.code ?? 'club_unavailable' }, { status: error.status ?? 503 });
      }
    });
  }
  private async subscription(accountID: string): Promise<{ active: boolean; expiresAt?: string }> {
    const saved = await this.ctx.storage.get<ClubEntitlement>(`subscription:${accountID}`);
    return saved ? checkAppleClub(this.env, accountID, saved) : { active: false };
  }
  private async resolve(admission: ClubAdmission, commit: boolean): Promise<void> {
    if (admission.status === 'committed') return;
    await this.ctx.storage.transaction(async tx => {
      const key = `admission:${admission.tableID}`;
      if (commit) await tx.put(key, { ...admission, status: 'committed' });
      else {
        for (const id of admission.chargedAccountIDs) {
          const usageKey = `usage:${admission.month}:${id}`;
          await tx.put(usageKey, Math.max(0, (await tx.get<number>(usageKey) ?? 0) - 1));
        }
        await tx.delete(key);
      }
    });
  }
  async alarm(): Promise<void> {
    // Never hold the ledger mutation queue while querying rooms: a room may
    // itself be awaiting admission. Compare the reservation revision afterward.
    const pending = await this.serial(async () => [...(await this.ctx.storage.list<ClubAdmission>({ prefix: 'admission:' })).values()].filter(x => x.status === 'reserved'));
    for (const admission of pending) {
      try {
        const result = await this.env.ROOMS.get(this.env.ROOMS.idFromName(admission.roomCode)).fetch('https://room/billing-status');
        if (!result.ok) continue;
        const room = await result.json() as { tableID?: string; started?: boolean };
        await this.serial(async () => {
          const latest = await this.ctx.storage.get<ClubAdmission>(`admission:${admission.tableID}`);
          if (latest?.status === 'reserved' && latest.revision === admission.revision) {
            await this.resolve(latest, room.tableID === admission.tableID && room.started === true);
          }
        });
      } catch { /* Retry without granting free starts or losing a reservation. */ }
    }
    await this.serial(async () => {
      const outstanding = [...(await this.ctx.storage.list<ClubAdmission>({ prefix: 'admission:' })).values()].some(x => x.status === 'reserved');
      if (outstanding) await this.ctx.storage.setAlarm(Date.now() + 60_000);
    });
  }
}
