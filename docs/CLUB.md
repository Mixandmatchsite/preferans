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
Verified deployment: `0a97e890-7802-4f71-92c7-42b74c68dfc1`. The live smoke
test verified authenticated Club status, public discovery, join, Ready, and
adding a bot. An all-guest table without a subscriber cannot start.
On 2026-12-01, the isolated Worker was configured with the Apple Sandbox
verification secrets and returned `purchasesAvailable: true`. A purchase and
restore on a physical iPhone are still required; status is not a transaction test.

On 2026-12-03, Sandbox purchase verification switched to manual redirect
handling and rejects all non-2xx Apple responses without following redirects.
Build 40 does not need to be reinstalled. After a verification error, first
try Restore purchases on the same game and StoreKit accounts.
The tester reported Club active after relaunch. The explicit Restore purchases
flow on a physical iPhone has not yet been confirmed.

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

## Internal TestFlight checkout build

Archive the Preferans Release scheme with
`SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) PREFERANS_CLUB_TESTFLIGHT'`,
`CODE_SIGN_ENTITLEMENTS=Preferans/PreferansClubSandboxTestFlight.entitlements`, and
upload using `AppStore/ExportOptions-ClubSandboxTestFlight.plist`. Never use the
public export settings for this archive. The flag selects the sandbox Worker
and its separate credential namespace, including the table directory and invites.
The iOS build uses the same product ID and the TestFlight StoreKit environment.
The regular Release configuration does not set this flag.

Both devices need the internal build to find the same public tables. To test
checkout, use Settings > Join Preferans Club and sign in with Apple in the
game. Choose an Apple storefront where the product is available. If you need
to use a separate US Sandbox Apple Account, install the build first, then
sign out of Media & Purchases only and sign in under Settings > Developer >
Sandbox Apple Account. Leave the main iCloud account alone. Confirm the
purchase prompt identifies Sandbox, then verify Club active and Restore
purchases with the same game and StoreKit accounts.

## App Store review build

Use the normal App Store export, without the internal-only compile flag or
entitlements override. The app reads StoreKit's verified AppTransaction on
launch. Sandbox uses the same isolated Worker and credential namespace as
build 40; production uses the owner Worker. If verification is unavailable,
the app starts without granting access to checkout. Launch-time invites are
retained until the environment is selected. Neither Worker accepts
transactions from the other environment.

The first Club submission requires the app version, subscription group
version and monthly subscription version in one review draft. Build 41 is
App Store eligible; build 40 is deliberately Internal Only. App Store Connect
required UPFRONT prices for all 175 territories even when only the US test
storefront was enabled. After submitting build 41, Club availability was aligned
with all 173 Preferans storefronts, with mainland China and Vietnam still
excluded. The submission retained manual release and stayed queued for review.
`AppStore/fill-club-pricing.mjs` records the original pricing setup and only
accepts the original USA-only draft. Do not use it to reprice existing offers
or broaden availability.

## Production rollout

The owner's `preferans-room-worker` uses `wrangler.owner.toml`, an independent
ClubLedger namespace, and `CLUB_STORE_ENVIRONMENT=Production`. Do not reuse
the Sandbox ledger or route Sandbox entitlements into production. Add the
production account's In-App Purchase credentials as Worker secrets:
`CLUB_APPLE_ISSUER_ID`, `CLUB_APPLE_KEY_ID`, and `CLUB_APPLE_PRIVATE_KEY`.
The last value is the original In-App Purchase `.p8` contents; never use an
App Store Connect upload key or put any private key in the app, Git or chat.
Apple collects payment and remits proceeds to the bank account configured in
App Store Connect under the Paid Apps Agreement. The Worker does not receive money.

Deploy with `CLUB_ENABLED=false` and `CLUB_ENFORCE_QUOTA=false` initially.
The first flag gates checkout/status; the second gates charging free starts.
Checkout can be enabled without enforcing a quota. Only enable checkout after
Sandbox purchase and restore pass, the release app supports Apple Sandbox review
without using production entitlements, and disclosures and storefronts match.
Leave the quota off until all supported players have an available purchase path
and compatible clients, and an end-to-end subscription test passes. On rollback,
disable quota first so existing players can still start tables.

On 2026-12-03, the owner Worker deployed version
`31c876dd-2fb2-45f5-ba81-33456676df39` with both flags off and no production
In-App Purchase secrets. Public discovery, three- and four-seat private deals,
and reconnect passed. The engine container and Sandbox deployment were not
changed.

Regular TestFlight UI builds use the live room server and do not enable checkout.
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
