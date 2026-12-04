# Build History

This file records App Store/TestFlight build provenance and review-facing changes.

## 1.0.4 (41) - App Store-eligible Club release

- Date: 2026-12-04. Signed and uploaded with Xcode 27.1. Build ID:
  `fd759536-cbc5-492f-9043-64bba77609f0`; `VALID`, `APP_STORE_ELIGIBLE`.
- Includes the build 40 polish and server-side fixes. The verified StoreKit
  app transaction selects production or the isolated Club Sandbox, without
  switching live account credentials. A missing verification never enables
  checkout and does not prevent offline play.
- Localized onboarding, first-launch invites and the StoreKit test paywall
  passed three simulator tests. A physical-device restore in build 41 is
  not claimed. The build 40 Sandbox purchase was reported active after relaunch.
- Club pricing: 175 Apple-equivalent UPFRONT prices with the existing USA
  $4.99 anchor. Privacy Policy and Terms
  for English, Russian and Ukrainian published; website source `8bc3935`.
- App Privacy: Other Diagnostic Data is not used to track. Purchase History
  is linked to the account, used for App Functionality, and not used to track.
- Submitted build 41, the Club group and Club Monthly together on 2026-12-04.
  Submission `b9561550-184c-4fc1-a995-999dd4498121`: all three items verified
  `WAITING_FOR_REVIEW`. No public release.
- Expanded Club Monthly from the USA-only test setup to all 173
  storefronts where Preferans is available, including Ukraine. Mainland China
  and Vietnam remain excluded. No price change, app availability change, or
  review restart.
- Manual release. Production checkout and quota remain disabled until launch
  readiness is confirmed. See [Club rollout](../docs/CLUB.md).

## 1.0.4 (40) - Club Sandbox Internal TestFlight

- Date: 2026-12-03. Source base: `e0a9c08` (build 39), with the localized
  Club and waiting-room changes and internal Sandbox configuration.
- Uses the isolated Club Worker for accounts, public tables, invites and
  StoreKit purchase verification. The host can see the Add bot button while
  waiting; it activates once a second player connects.
- Signed and uploaded with Xcode 27.1. Build ID:
  `b6e171dc-d7a1-4452-a584-4112e7a84064`; `VALID`, `INTERNAL_ONLY`, and
  available in the manual Club Sandbox Internal QA group.
- Verified that two connected, Ready test players could fill both empty seats
  at a four-player table. A purchase and restore on an iPhone are pending.
- No production deployment, external beta review or public App Review submission.

## 1.0.4 (39) - Internal TestFlight

- Date: 2026-12-01.
- Source base: `9dec579` (PR #15), plus the build 38 and 39 changes recorded here.
- Uses the Guru of Cards invite URL; a valid invitation opens the online lobby
  without requiring the first-run tour.
- Restored the shared felt background for auction buttons; only the spade
  and club glyphs use black ink.
- Added the illustrated Club screen to Settings, onboarding, and the online lobby.
- Signed and uploaded with Xcode 27.1. Build ID:
  `728f9210-43ae-4e24-9a6c-2dac929bfb4e`; `VALID` and available in the
  internal Testers group. No App Review submission.
- The app uses the live room server and does not enable checkout or enforce
  the Club allowance. See [Club Sandbox and rollout](../docs/CLUB.md) for
  the separate purchase and restore test and the review prerequisites.
- The [subscription review screenshot](Media/Club/Preferans-Club-Monthly-Review.png)
  was captured with local StoreKit and attached to the subscription metadata,
  not submitted for review.

## 1.0.4 (38) - Internal TestFlight

- Date: 2026-11-30. Source base: `9dec579` (PR #15).
- Split online table search and creation into separate flows, reduced
  lobby scrolling, localized bot profile labels, and moved bidding to one row.
- Switched shared invitations to Guru of Cards with a web fallback for
  installation and manual code entry.
- Build ID: `f29b4694-5bf7-4995-a3f6-cce880120c88`; `VALID` and
  available in internal TestFlight. No App Review submission.

## 1.0.2 (28) - Internal TestFlight and European Store Metadata

- Date: 2026-10-15.
- Source base: `f7dbbaf` public-lobby feature, based on `b2c1d76` misere fix.
- Operational changes made by: Codex at Dmytro Gusev's request.
- Added public-table discovery, settings, readiness and waiting-room lifecycle.
- Renamed display conventions to Vienna, Prague and Berlin, preserving stored IDs.
- Added a safe invite-only fallback while the production public directory is unavailable.
- Fixed public-room global identity disclosure and a leave/rejoin library-removal race.
- Bumped the iOS app from 1.0.1 (27) to 1.0.2 (28).
- Signed Release archive and upload succeeded; Apple processing state `VALID`.
- Build ID: `eca4773c-36c9-4ef4-936f-dd7b353fb08e`.
- Verified available in the existing internal Testers group; internal Pediki also
  has access to all builds. Saved explicit backend-limitation testing notes.
- Added 24 App Store metadata localizations, refreshed iPhone/iPad screenshots,
  an actual app preview recording, Header/Search Results assets and draft PPO.
- No production backend deployment, external beta review, App Review submission
  or public release. Published 1.0.1 (27) remains unchanged.
- Rollout prerequisites and evidence: `AppStore/Release-1.0.2.md`, `ReleaseEvidence/`.
- Release tag: `testflight/1.0.2-build-28` records the full release work.

## 1.0.1 (27) - Navy App Icon

- Date: 2026-09-12
- Source base: tested build `1.0.1 (26)`, commit `cf541f5`.
- Operational change made by: Codex at Dmytro Gusev's request.
- Replaced all app icon sizes with the user-selected navy two-ace `Pref` design.
- Bumped `CURRENT_PROJECT_VERSION` from `26` to `27`.
- No gameplay, networking, privacy, or account-flow changes.
- Preserves the refreshed iPhone/iPad screenshots for version `1.0.1` in App Store Connect.
- Build source commit: `e63765c` (Git author: `DmytroGusev <dmytro.gusev@gmail.com>`).
- All 18 icon slots verified for expected dimensions and no alpha channel.
- Signed iOS archive and strict code-signature verification passed.
- App Store Connect upload processed successfully with status `VALID`.
- App Store Connect build ID: `201bf07c-dc05-412e-bfa0-d0154dd6b2ac`.
- Selected for version `1.0.1` (`PREPARE_FOR_SUBMISSION`); not submitted for review.
- All ten refreshed screenshots preserved; review notes and What's New updated for the icon.
- Git tag: `appstore/1.0.1-build-27` points to exact build source `e63765c`.

## 1.0.1 (26) - App Store Connect

- Date: 2026-09-08
- Git commit: `ea4ae2f fix(spectator): complete four-seat bot matches and preserve rematch pace`
- Source update authored by: `ontofractal <v@ontofractal.com>`
- Source base: build `1.0.1 (25)`, commit `7e96414`

Changes included in this release:

- Improved authoritative online play, durable actions, reconnect recovery, and seat/account validation.
- Improved game flow around settlements, completed-trick visibility, no-trump bid labels, and score summaries.
- Added persistent table themes and simplified the table setup flow.
- Completed and bounded three- and four-player bot match coverage, including rematch pacing.
- Bumped `CURRENT_PROJECT_VERSION` from `25` to `26`.

Verification:

- `swift test`: 499 tests passed, 3 environment-dependent integration tests skipped.
- iOS simulator build: completed successfully.
- Signed App Store archive: completed successfully.
- App Store Connect upload: build `1.0.1 (26)` processed successfully with status `VALID`.

## 1.0.1 (25) - App Store Connect

- Date: 2026-07-27
- Git commit: `7e96414 Fix rules scoring and soften table palette for build 25`
- Operational change made by: Codex in the rules and comfort visual audit session
- Source base: build `1.0 (24)`, commit `f6be093`; version raised because App Store Connect closed the `1.0` upload train.

Changes:

- Fixed 10-trick contracts configured for mandatory whist: defenders now enter and complete the whist round instead of being skipped directly into play.
- Added regression coverage for all-pass opening lead order with three and four players.
- Added a formal Leningrad rule profile with doubled contract values, semi-responsible whist, and gentleman single-whist scoring.
- Softened the felt, accent, surface, and vignette tokens to reduce sustained contrast fatigue during long sessions.
- Bumped `CURRENT_PROJECT_VERSION` from `24` to `25`.

Verification:

- `swift test`: 190 tests passed, 1 environment-dependent integration test skipped.
- `xcodebuild build -project Preferans.xcodeproj -scheme Preferans -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- `xcodebuild archive`: signed Store archive completed successfully.
- App Store Connect upload: `1.0.1 (25)` is `VALID` and ready for TestFlight.

## 1.0 (24) - App Store Connect

- Date: 2026-07-06
- Git commit: `fda2fa4 Add first launch onboarding and ATT prompt path for build 24`
- Operational change made by: Codex in the onboarding and ATT reliability session
- Source base: build `1.0 (23)`, commit `b37c4c1`
- App Store upload: uploaded successfully; package processed as `VALID` and attached to version `1.0`

Changes:

- Added a first-run four-slide onboarding experience with native SwiftUI illustrations for cards, table play, online room invites, and pulka scoring.
- Added a persistent onboarding completion flag so the flow appears only after a fresh install/reset.
- Added an explicit onboarding-level ATT request path: the app asks automatically after onboarding appears, and retries on onboarding completion if iOS status is still `notDetermined`.
- Bumped `CURRENT_PROJECT_VERSION` from `23` to `24`.

Verification:

- `xcodebuild build -project Preferans.xcodeproj -scheme Preferans -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- `xcodebuild archive -project Preferans.xcodeproj -scheme Preferans -configuration Release -destination 'generic/platform=iOS'`
- `xcodebuild -exportArchive` with App Store Connect API key upload
- App Store Connect API check: version `1.0`, state `PREPARE_FOR_SUBMISSION`, attached build `24`

## 1.0 (23) - App Store Connect

- Date: 2026-07-06
- Git commit: `5c0e570 Request ATT from active app lifecycle for build 23`
- Operational change made by: Codex in the ATT prompt fix session
- Source base: build `1.0 (22)`, commit `d2cb285`
- App Store upload: uploaded successfully; package processed as `VALID` and attached to version `1.0`

Changes:

- Moved the automatic App Tracking Transparency request from a SwiftUI scene-phase modifier to a UIKit `UIApplicationDelegate.applicationDidBecomeActive` hook.
- Kept a one-second delay after active launch so the system prompt is requested only after the first screen is visible.
- Bumped `CURRENT_PROJECT_VERSION` from `22` to `23`.

Verification:

- `xcodebuild build -project Preferans.xcodeproj -scheme Preferans -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- `xcodebuild archive -project Preferans.xcodeproj -scheme Preferans -configuration Release -destination 'generic/platform=iOS'`
- `xcodebuild -exportArchive` with App Store Connect API key upload
- App Store Connect API check: version `1.0`, state `PREPARE_FOR_SUBMISSION`, attached build `23`

## 1.0 (22) - App Store Connect

- Date: 2026-07-06
- Git commit: `d1b7849 Fix first launch ATT prompt gating for build 22`
- Operational change made by: Codex in the ATT prompt fix session
- Source base: build `1.0 (21)`, commit `3ec23d5`

Changes:

- Changed first-launch ATT request logic to use the real iOS `ATTrackingManager.trackingAuthorizationStatus` instead of suppressing the prompt with the app's local `trackingPermissionRequested` audit flag.
- Moved the automatic request to the active scene phase so iOS can present the system prompt after the first screen is visible.
- Bumped `CURRENT_PROJECT_VERSION` from `21` to `22`.

Verification:

- `xcodebuild build -project Preferans.xcodeproj -scheme Preferans -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`

## 1.0 (21) - App Store Connect

- Date: 2026-07-06
- Git commit: `ffa2419 Request ATT permission on first launch for build 21`
- Operational change made by: Codex in the App Store privacy-compliance session
- Source base: build `1.0 (20)`, commit `9dd7b2a`
- App Store upload: uploaded successfully; package processed as `VALID` and attached to version `1.0`

Changes:

- Added a first-launch App Tracking Transparency request path so the system permission sheet appears automatically when iOS tracking status is not determined.
- Kept the Settings -> Privacy status and manual request button for reviewers and users who inspect privacy controls later.
- Bumped `CURRENT_PROJECT_VERSION` from `20` to `21`.

Verification:

- `xcodebuild build -project Preferans.xcodeproj -scheme Preferans -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- `xcodebuild archive -project Preferans.xcodeproj -scheme Preferans -configuration Release -destination 'generic/platform=iOS'`
- `xcodebuild -exportArchive` with App Store Connect API key upload
- App Store Connect API check: version `1.0`, state `PREPARE_FOR_SUBMISSION`, attached build `21`

## 1.0 (20) - App Store Connect

- Date: 2026-07-03
- Git tag: `appstore/1.0-build-20`
- Git commit: `a529b54 Fix launch crash for App Store build 20`
- Repository author recorded by Git: `DmytroGusev <dmytro.gusev@gmail.com>`
- Operational change made by: Codex in the App Store review-fix session
- Source base: build `1.0 (19)`, commit `32c0389`
- App Store upload: uploaded successfully; package processing started in App Store Connect

Changes:

- Fixed launch crash found after App Review rejected build `1.0 (19)`.
- Removed the unused launch-time `HostedOnlineGameCoordinator` from `PreferansApp`.
- This prevents `defaultCloudStore()` and `CloudKitGameArchiveStore` from creating a `CKContainer` during initial app launch.
- Kept online room functionality lazy through the lobby/session flow instead of constructing CloudKit-backed online state before the first screen.
- Bumped `CURRENT_PROJECT_VERSION` from `19` to `20`.

Verification:

- `swift test --filter LobbyViewModelTests/testOnlinePlayerNameIsRequiredBeforeCreateJoinOrDebugRoom`
- `xcodebuild build -project Preferans.xcodeproj -scheme Preferans -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- Cold launch on iPad simulator after uninstall/reinstall.
- `xcodebuild archive` for iOS Release.
- `xcodebuild -exportArchive` upload to App Store Connect succeeded.

## 1.0 (19) - App Store Connect

- Date: 2026-07-03
- Git tag: `appstore/1.0-build-19`
- Git commit: `32c0389 Prepare App Store build 19 privacy compliance`
- Repository author recorded by Git: `DmytroGusev <dmytro.gusev@gmail.com>`
- Operational change made by: Codex in the App Store privacy-compliance session
- Source base: build `1.0 (18)`, commit `e5d88e8`
- App Store upload: uploaded successfully, but later rejected by automated App Review launch-crash check

Changes:

- Added App Tracking Transparency permission flow in `Settings -> Privacy -> Request tracking permission`.
- Added `NSUserTrackingUsageDescription`.
- Added in-app account deletion flow in `Settings -> Account -> Delete account data`.
- Updated App Store review notes, privacy checklist, and privacy policy.
- Bumped `CURRENT_PROJECT_VERSION` from `18` to `19`.

## 1.0 (18) - TestFlight Baseline

- Date: 2026-06-13
- Git tag: `testflight/1.0-build-18`
- Git commit: `e5d88e8 Prepare TestFlight build 18`
- Repository author recorded by Git: `DmytroGusev <dmytro.gusev@gmail.com>`
- Notable prior contributor commits included before this baseline: `ontofractal <v@ontofractal.com>` commits through `3f4e593 Calculate pulka settings per player`

Notes:

- Build `1.0 (18)` is the baseline used for the build `19` privacy-compliance update.
- Build `1.0 (20)` is the current App Store candidate after fixing the launch crash.
