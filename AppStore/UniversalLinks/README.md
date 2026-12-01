# Universal Links

Build 38 production invites use `https://guruofcards.com/apps/preferans/join/{ROOM_CODE}`.
Deploy the `guruofcards/join` fallback only to `/apps/preferans/join/`, and merge
the Preferans route into the domain's `/.well-known/apple-app-site-association`
if other apps already use that file. It must return JSON without a redirect.
The web page also opens the existing app scheme for older installs, or displays
the code for manual entry. The client accepts older links to the current owner
Worker, but not rooms on the retired backend. Debug QA links stay on their
own backends.

## Historical domains

Host `apple-app-site-association` at:

```text
https://preferans.game/.well-known/apple-app-site-association
```

The beta Worker also serves the same file at:

```text
https://preferans-room-worker.ontofractal.workers.dev/.well-known/apple-app-site-association
```

Requirements:

- Serve with `Content-Type: application/json`.
- Do not add a `.json` file extension.
- Keep the app ID as `3WSQ6X9CDT.com.mixandmatch.preferans`.
- Keep `applinks:preferans.game` enabled in Apple Developer and Xcode.
- Keep `applinks:preferans-room-worker.ontofractal.workers.dev` enabled for public beta invites until the production domain is live.

Invite links use:

```text
https://preferans.game/join/{ROOM_CODE}
```

Public beta invite links may use:

```text
https://preferans-room-worker.ontofractal.workers.dev/join/{ROOM_CODE}
```
