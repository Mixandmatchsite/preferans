import { AccountStateError, sha256Hex } from './account-state.ts';

export const CLUB_PRODUCT_ID = 'com.mixandmatch.preferans.club.monthly';
export const FREE_PULKAS = 5;
export interface ClubAdmission {
  tableID: string;
  roomCode: string;
  month: string;
  accountIDs: string[];
  chargedAccountIDs: string[];
  sponsorAccountID?: string;
  status: 'reserved' | 'committed';
  createdAt: string;
  revision: string;
}
export interface ClubEntitlement {
  originalTransactionID: string;
  environment: 'Production' | 'Sandbox';
}
export function monthKey(now = new Date()): string { return now.toISOString().slice(0, 7); }
export function nextMonth(now = new Date()): string {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1)).toISOString();
}
export async function appAccountToken(accountID: string): Promise<string> {
  const hex = await sha256Hex(`preferans-club-v1:${accountID}`);
  return `${hex.slice(0,8)}-${hex.slice(8,12)}-5${hex.slice(13,16)}-a${hex.slice(17,20)}-${hex.slice(20,32)}`;
}
export function planAdmission(
  tableID: string, roomCode: string, accountIDs: string[],
  usage: Record<string, number>, subscribers: ReadonlySet<string>, now = new Date()
): ClubAdmission {
  const roster = [...new Set(accountIDs)].sort();
  if (!tableID || !roomCode || roster.length < 1 || roster.length > 4 || roster.some(id => !/^(apple|guest):.+/.test(id))) {
    throw new AccountStateError('invalid_club_roster', 'Invalid online table roster.');
  }
  const sponsorAccountID = roster.find(id => subscribers.has(id));
  if (!sponsorAccountID) {
    if (roster.some(id => !id.startsWith('apple:'))) {
      throw new AccountStateError('club_sign_in_required', 'Sign in with Apple for five free online pulkas each month, or play at a Club member’s table.', 403);
    }
    if (roster.some(id => (usage[id] ?? 0) >= FREE_PULKAS)) {
      throw new AccountStateError('online_quota_exhausted', 'A player has used their five free online pulkas this month. Any seated player can subscribe to Preferans Club to unlock the whole table.', 403);
    }
  }
  return { tableID, roomCode, month: monthKey(now), accountIDs: roster,
    chargedAccountIDs: sponsorAccountID ? [] : roster, sponsorAccountID,
    status: 'reserved', createdAt: now.toISOString(), revision: crypto.randomUUID() };
}
