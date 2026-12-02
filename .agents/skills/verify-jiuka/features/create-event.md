# Create event

Create event lets an authenticated organizer publish a standalone or group basketball/badminton session at `/create-event` or `/group/:id/create-event`, validating future time, capacity, and pricing mode.

## Sub-features

- `create-auth-guard` blocks unauthenticated access to `/create-event` and redirects to `/login?from=/create-event`.
- `create-form-fields` captures sport, district, venue, date/time, max players, pre-arranged friends count, organizer playing flag, and cost mode.
- `create-validation` rejects past start times or `existingPlayers > maxPlayers` with `請確認時間仍在未來，且已有人數沒有超過總名額。`.

## How to get to it (user POV)

- Navigate to `/create-event` while signed in, or click create event from a group detail page (`/group/:id/create-event`).

## Driving it with Chrome DevTools MCP

Preconditions:

- Jiuka Web is healthy at `http://127.0.0.1:4175/` and Doctor passes.
- Authenticated test session is required to pass the `/login` guard.

- **Verify auth guard (unauthenticated).** Navigate to `http://127.0.0.1:4175/create-event`. Run `take_snapshot` and confirm redirection to `/login` (`使用 Google 帳號登入`).
- **Fill and submit (authenticated session).** When signed in, fill district, venue, cost, max players (`10`), and friends (`0`), then submit. Confirm navigation pops back and the created event appears in `/` or `/my-events`.
- **Proof.** Save before/after `take_snapshot` and `take_screenshot` files to `artifacts/verify-jiuka/<RUN_ID>/create-event/`.

## Gotchas

- Without a real authenticated Firebase session, `/create-event` cannot be reached through the router guard; report the unmet auth precondition if testing only with demo Firebase config.
- `existingPlayers` automatically adds `1` when `_organizerPlaying` is true; entering `friends` equal to `maxPlayers` while `_organizerPlaying` is checked triggers the capacity error.
