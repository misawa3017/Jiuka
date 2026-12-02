# Event detail

Event detail displays a single event at `/event/:id` to both guests and signed-in users, including time, district, venue, cost breakdown, remaining spots, and join/leave/waitlist actions.

## Sub-features

- `detail-public-view` allows unauthenticated users to open `/event/:id` directly without being redirected to `/login`.
- `detail-cost-display` renders either fixed per-person cost (`每人固定 <cost> 元`) or estimated total-venue split (`整場場租 <cost> 元；每人預估 <estimated> 元`).
- `detail-guest-cta` prompts guests with `使用 Google 登入後報名`.
- `detail-join-leave` lets signed-in non-organizer users join (`我要報名` / `加入候補`) or cancel (`取消報名` / `取消候補` with confirmation dialog).

## How to get to it (user POV)

- Tap an event card on `/` (`ExploreScreen`) or `/my-events`.
- Open a shared deep link `http://127.0.0.1:4175/event/<eventId>` directly.

## Driving it with Chrome DevTools MCP

Preconditions:

- Jiuka Web is healthy at `http://127.0.0.1:4175/` and Doctor passes.
- For full event data rendering, a seeded test Firebase project with an open future event `<eventId>` is required.

- **Open deep link as guest.** Navigate to `http://127.0.0.1:4175/event/<eventId>`. Run `take_snapshot`. Confirm the app does not redirect to `/login` and renders the event detail scaffold.
- **Verify guest join prompt.** Confirm `使用 Google 登入後報名` is shown for open future events, and clicking it navigates to `/login?from=%2Fevent%2F<eventId>`.
- **Verify join/leave transactions (isolated harness).** Run `flutter test test/event_repository_test.dart test/event_model_test.dart` to prove participant subcollection writes, idempotency, and cost estimation rules.
- **Proof.** Save browser snapshots/screenshots and `flutter test` output to `artifacts/verify-jiuka/<RUN_ID>/event-detail/`.

## Gotchas

- Running with demo Firebase config without seeded Firestore data will show a loading/error state on `/event/<eventId>` instead of event details. Report the missing Firebase seed precondition rather than faking a pass.
- Leaving an event invokes the `leaveEvent` callable Cloud Function in `asia-east1`; local Firestore rules emulator alone does not execute Cloud Functions unless the Functions emulator is also running and wired.
