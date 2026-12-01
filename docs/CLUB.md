# Preferans Club

Offline play is free and has no Club dependency. A new online pulka uses
one entry from each seated human's five-pulka allowance (Apple game account,
calendar month in UTC). Finding a table, joining, adding bots, reconnecting,
and later deals use no entries. Any seated, active subscriber covers the
whole table, including guests and players with no remaining entries.
Guests without a subscriber must sign in with Apple for their own allowance.

The paywall uses StoreKit's localized price, not a hard-coded price. The
intended US monthly price is $4.99. The product ID is
`com.mixandmatch.preferans.club.monthly`. The app verifies purchases with
the Worker before finishing the StoreKit transaction. Restore runs
`AppStore.sync()` and verifies current entitlements against the same game
account. The original transaction ID and store environment are associated
with that account on the server; no card or billing details are stored.

## Apple Sandbox checklist

The isolated Worker is deployed at
<https://preferans-club-sandbox.dmytro-gusev.workers.dev/health>.
Verified deployment: `0568f438-642a-431e-a6fe-29163ada3dbf`. The live smoke
test verified authenticated Club status, public discovery, join, Ready, and
adding a bot. An all-guest table without a subscriber cannot start.
On 2026-12-01, the isolated Worker was configured with the Apple Sandbox
verification secrets and returned `purchasesAvailable: true`. A purchase and
restore on a physical iPhone are still required; status is not a transaction test.

1. In App Store Connect verify that the subscription is available to the
   US test storefront, the product reference name, ID, localized name and
   price are set, and the paid
   apps agreement is active. Create or select a US Sandbox Apple Account.
2. The Sandbox Worker already has its Apple credentials. If rotating them,
   open **preferans-club-sandbox** in Cloudflare, not the live Worker. Set
   the issuer ID, key ID and complete original `.p8` contents as
   `CLUB_APPLE_ISSUER_ID`, `CLUB_APPLE_KEY_ID`, and
   `CLUB_APPLE_PRIVATE_KEY` respectively, under Settings > Variables and
   Secrets, then deploy that Worker revision. Use
   an [In-App Purchase key](https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/generate-keys-for-in-app-purchases).
   Don't add the private key to the repository or app bundle. This Worker
   accepts only Sandbox purchases and has no production data.
3. In Xcode use the **Preferans Club Sandbox** scheme and Run on a test iPhone
   with Developer Mode. This signs and runs the Debug app with
   `-preferansClubSandbox`. Keep StoreKit Configuration set to None.
   Start it from Xcode, not the Home Screen, so it receives the argument.
   The app shares the production bundle ID for StoreKit; use a test device.
   Use the Sandbox Apple Account for StoreKit and sign into the game with
   the normal in-app Sign in with Apple flow. They are separate logins.
4. Start five online pulkas on two signed-in devices. Verify the next
   table shows the paywall before dealing. Buy on the non-host device and
   retry on the host. Verify both players can play without spending a free entry.
5. Reinstall, sign into the same game account, then use Restore purchases.
   Confirm Club is still active and covers a guest. Test a different game
   account, an expired subscription, and a failed purchase. Confirm none
   of these grants Club.

[Apple Sandbox instructions](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox)
are separate from mocked Worker tests and local Xcode StoreKit tests.

## Production rollout

Leave `CLUB_ENABLED=false` until real Sandbox purchase and restore pass,
the subscription is saleable where the app offers Club, disclosures match
the build, and compatible clients with the paywall can be rolled out. The
TestFlight UI build uses the live room server and does not enable checkout.
The first subscription and its group must be included with a new app version
in the same App Review submission. On 2026-12-01, the draft contained only
the group, and App Store Connect flagged both the new app version and the
subscription as missing from that draft. The review screenshot is already
attached and recorded in `AppStore/Media/Club/Preferans-Club-Monthly-Review.png`.
When checkout is ready for review, update the review notes and give reviewers
the path **Settings > Join Preferans Club > Sign in with Apple** and the
purchase, restore, and whole-table access steps.

The public Worker is production-only; it deliberately rejects Sandbox
transactions. Before review, verify that the build submitted to Apple can
exercise checkout and restore through an isolated Sandbox backend without
granting production entitlements or affecting live tables. Do not enable
Sandbox purchases on the live Worker. No release or App Review action is
part of this checklist.
