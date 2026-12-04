import { AccountStateError } from './account-state.ts';
import { appAccountToken, CLUB_PRODUCT_ID, type ClubEntitlement } from './club-state.ts';

export interface ClubAppleConfig {
  CLUB_APPLE_ISSUER_ID?: string;
  CLUB_APPLE_KEY_ID?: string;
  CLUB_APPLE_PRIVATE_KEY?: string;
  CLUB_STORE_ENVIRONMENT?: string;
  APPLE_CLIENT_ID?: string;
}
interface AppleTransaction {
  bundleId?: string; productId?: string; appAccountToken?: string;
  originalTransactionId?: string; environment?: string;
  expiresDate?: number; revocationDate?: number; type?: string;
}
interface AppleRenewal { gracePeriodExpiresDate?: number; }

// These payloads are read ONLY from an authenticated HTTPS response fetched
// directly from Apple. A client-supplied JWS or expiry is never accepted here.
function appleResponsePayload<T>(value: unknown): T {
  try {
    if (typeof value !== 'string' || value.split('.').length !== 3) throw new Error();
    const part = value.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(atob(part.padEnd(Math.ceil(part.length / 4) * 4, '='))) as T;
  } catch { throw new AccountStateError('apple_billing_unavailable', 'Apple subscription verification is temporarily unavailable.', 503); }
}
function base64(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}
export async function appleAuthorization(config: ClubAppleConfig, now = new Date()): Promise<string> {
  if (!config.CLUB_APPLE_ISSUER_ID || !config.CLUB_APPLE_KEY_ID || !config.CLUB_APPLE_PRIVATE_KEY) {
    throw new AccountStateError('club_not_configured', 'Subscriptions are not available yet. Please try again later.', 503);
  }
  const encode = (value: unknown) => base64(new TextEncoder().encode(JSON.stringify(value)));
  const unsigned = `${encode({ alg: 'ES256', kid: config.CLUB_APPLE_KEY_ID, typ: 'JWT' })}.${encode({
    iss: config.CLUB_APPLE_ISSUER_ID, iat: Math.floor(now.getTime()/1000), exp: Math.floor(now.getTime()/1000)+300,
    aud: 'appstoreconnect-v1', bid: config.APPLE_CLIENT_ID ?? 'com.mixandmatch.preferans'
  })}`;
  const pem = config.CLUB_APPLE_PRIVATE_KEY.replace(/-----[^-]+-----/g, '').replace(/\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), c => c.charCodeAt(0)), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const signature = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${base64(new Uint8Array(signature))}`;
}

export async function checkAppleClub(
  config: ClubAppleConfig, accountID: string, entitlement: ClubEntitlement,
  fetcher: typeof fetch = fetch, now = new Date()
): Promise<{ active: boolean; expiresAt?: string; entitlement: ClubEntitlement }> {
  if (!/^\d{1,40}$/.test(entitlement.originalTransactionID)) throw new AccountStateError('invalid_transaction', 'Invalid Apple transaction.');
  const expected = config.CLUB_STORE_ENVIRONMENT === 'Sandbox' ? 'Sandbox' : 'Production';
  if (entitlement.environment !== expected) {
    throw new AccountStateError('invalid_store_environment', 'This purchase belongs to another store environment.', 403);
  }
  const host = entitlement.environment === 'Sandbox' ? 'https://api.storekit-sandbox.apple.com' : 'https://api.storekit.apple.com';
  const authorization = `Bearer ${await appleAuthorization(config, now)}`;
  // Never send the Apple bearer token to a redirect target.
  const response = await fetcher(`${host}/inApps/v1/subscriptions/${entitlement.originalTransactionID}`, {
    headers: { authorization }, signal: AbortSignal.timeout(8_000), redirect: 'manual'
  }).catch(() => undefined);
  if (!response?.ok) throw new AccountStateError('apple_billing_unavailable', 'Apple could not verify the subscription. Try restoring purchases again.', 503);
  const body = await response.json() as { data?: Array<{ lastTransactions?: Array<{ status?: number; signedTransactionInfo?: string; signedRenewalInfo?: string }> }> };
  const token = await appAccountToken(accountID);
  let matched = false;
  let expiry = 0;
  for (const group of body.data ?? []) for (const entry of group.lastTransactions ?? []) {
    const transaction = appleResponsePayload<AppleTransaction>(entry.signedTransactionInfo);
    if (transaction.productId !== CLUB_PRODUCT_ID || transaction.bundleId !== (config.APPLE_CLIENT_ID ?? 'com.mixandmatch.preferans')
        || transaction.environment !== entitlement.environment
        || transaction.originalTransactionId !== entitlement.originalTransactionID) continue;
    if (transaction.appAccountToken?.toLowerCase() !== token) continue;
    matched = true;
    if (transaction.revocationDate !== undefined) continue;
    let until = transaction.expiresDate ?? 0;
    if (entry.status === 4 && entry.signedRenewalInfo) {
      until = appleResponsePayload<AppleRenewal>(entry.signedRenewalInfo).gracePeriodExpiresDate ?? 0;
    } else if (entry.status !== 1) continue;
    if (Number.isFinite(until) && until > now.getTime()) expiry = Math.max(expiry, until);
  }
  if (!matched) throw new AccountStateError('purchase_account_mismatch', 'This subscription is linked to another Preferans account. Sign in with the Apple account used to purchase it.', 403);
  return { active: expiry > now.getTime(), ...(expiry ? { expiresAt: new Date(expiry).toISOString() } : {}), entitlement };
}
