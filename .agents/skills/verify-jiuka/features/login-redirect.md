# Login redirect

Login redirect sends unauthenticated users from protected routes or the guest login button to `/login` with a safe `from` return parameter, and displays the Google sign-in entry.

## Sub-features

- `login-guest-cta` navigates from `/` `Google 登入` button to `/login?from=/`.
- `login-route-guard` redirects unauthenticated visits to `/create-event`, `/my-events`, `/groups`, or `/profile` to `/login?from=<route>`.
- `login-screen-ui` renders `Jiuka 揪咖`, subtitle `找球友，一起分攤場地費`, and `使用 Google 帳號登入`.
- `login-return-flow` returns to `/event/:id` after sign-in and blocks external/loop `from` URLs (covered via `flutter test integration_test/google_login_test.dart`).

## How to get to it (user POV)

- Click `Google 登入` in the top-right app bar on `/`.
- Navigate directly to a protected route such as `http://127.0.0.1:4175/#/create-event` or `http://127.0.0.1:4175/create-event`.
- Click `使用 Google 登入後報名` on a public `/event/:id` page while logged out.

## Driving it with Chrome DevTools MCP

Preconditions:

- Jiuka Web is healthy at `http://127.0.0.1:4175/` and Doctor passes.
- User is unauthenticated.

- **Click guest login.** From `/`, run `click` on the `Google 登入` button. Wait for `使用 Google 帳號登入` (`wait_for`), then run `take_snapshot` and `take_screenshot`. Confirm `Jiuka 揪咖`, `找球友，一起分攤場地費`, and `使用 Google 帳號登入` are visible.
- **Test protected route guard.** Navigate to `http://127.0.0.1:4175/create-event` with `navigate_page`. Run `take_snapshot` and verify `authRedirect` sends the browser to `/login` showing `使用 Google 帳號登入` rather than the create-event form.
- **Verify return redirect logic.** Run `flutter test test/auth_repository_test.dart test/widget_test.dart` and save stdout + exit code `0` as the isolated OAuth return-flow proof.
- **Proof.** Save before/after `take_snapshot` outputs and `take_screenshot` PNGs to `artifacts/verify-jiuka/<RUN_ID>/login-redirect/`.

## Gotchas

- Clicking `使用 Google 帳號登入` in a browser with demo Firebase credentials cannot complete real Google OAuth; do not claim OAuth sign-in succeeded unless connected to an authorized test Firebase project with a real test Google account.
- GoRouter in Flutter Web may use hash (`/#/create-event`) or path (`/create-event`) URLs depending on `UrlPathStrategy`; `authRedirect` handles `state.uri.path` in both cases.
