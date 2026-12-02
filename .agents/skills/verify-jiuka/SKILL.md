---
name: verify-jiuka
description: "Verify Jiuka (揪咖) Flutter Web app, routing, auth guards, and Firebase rules end to end. Use when proving UI flows, navigation, event exploration, or login redirects work in a real browser."
---

# Verify Jiuka (揪咖)

Drive the **Jiuka** Flutter Web MVP (`build/web`) through a real browser via **Chrome DevTools MCP**, backed by `flutter test` and the Firestore Rules emulator. Read [features/README.md](features/README.md) before driving a feature.

## Surface

- **Primary surface:** Flutter Web SPA (`Jiuka 揪咖`), routed by `GoRouter` (`/`, `/login`, `/groups`, `/my-events`, `/create-event`, `/event/:id`, `/profile`).
- **Secondary harnesses:**
  - Flutter unit, widget, and integration tests (`test/`, `integration_test/google_login_test.dart`).
  - Firestore Security Rules emulator (`.rules-test/rules.test.cjs` on `demo-jiuka-rules`).

## Isolation

- Each verification run serves `build/web` on its own ephemeral localhost port (`127.0.0.1:<PORT>`, default `4175`) and writes proof artifacts to `artifacts/verify-jiuka/<RUN_ID>/`.
- Never drive a user's existing `flutter run` session or a shared production Firebase project.
- On Windows, run `flutter` commands with `BypassSandbox: true` if the Flutter SDK lives outside the workspace sandbox.

## Launch

1. **Build Flutter Web** (provide real test Firebase `--dart-define` values from environment variables when testing against a Firebase test project, or explicit demo values for UI/route smoke verification):

   ```powershell
   flutter build web --no-pub `
     --dart-define=FIREBASE_API_KEY=demo-api-key `
     --dart-define=FIREBASE_APP_ID=1:000000000000:web:demo `
     --dart-define=FIREBASE_PROJECT_ID=demo-jiuka-verify `
     --dart-define=FIREBASE_MESSAGING_SENDER_ID=000000000000 `
     --dart-define=FIREBASE_AUTH_DOMAIN=demo-jiuka-verify.firebaseapp.com
   ```

2. **Start an isolated static SPA server** in the background and record its PID (`$serverPid`) so cleanup stops only this process:

   ```powershell
   $proc = Start-Process -FilePath python -ArgumentList "-m", "http.server", "4175", "--bind", "127.0.0.1", "--directory", "build/web" -PassThru -WindowStyle Hidden
   $proc.Id | Out-File -Encoding ascii artifacts/verify-jiuka/$RUN_ID/server.pid
   ```

3. **Wait for ready:** Run **Doctor** below until HTTP 200 succeeds, then open `http://127.0.0.1:4175/` with Chrome DevTools MCP (`new_page`) and wait for the semantic tree (`take_snapshot`) to show `找打球場次` or `Google 登入`.

## Doctor

Run this read-only check before driving any feature:

```powershell
$serverPid = Get-Content artifacts/verify-jiuka/$RUN_ID/server.pid
Get-Process -Id $serverPid -ErrorAction Stop | Select-Object Id, ProcessName
$resp = Invoke-WebRequest -Uri "http://127.0.0.1:4175/" -UseBasicParsing -TimeoutSec 5
if ($resp.StatusCode -ne 200 -or $resp.Content -notmatch "Jiuka") { throw "Unexpected response from Jiuka web server" }
```

Also verify `flutter analyze` reports 0 compilation errors before trusting a build.

## Drive

- Use **Chrome DevTools MCP** (`new_page`, `navigate_page`, `take_snapshot`, `take_screenshot`, `click`, `fill`, `wait_for`) to interact with the live Flutter Web UI.
- Prefer Flutter semantic/ARIA labels (`Google 登入`, `找打球場次`, `搜尋地區`, `任何日期`, `使用 Google 帳號登入`) captured from `take_snapshot` rather than pixel coordinates.
- Flutter Web renders CanvasKit/Skia by default; if `take_snapshot` only shows `button "Enable accessibility"`, activate Flutter semantics via `evaluate_script` (`() => { const el = document.querySelector('flt-semantics-placeholder'); if (el) { el.click(); return 'clicked'; } return 'not-found'; }`) before calling `take_snapshot` again (direct `click` on the 1x1 placeholder can time out).
- Follow the exact preconditions and action steps in the corresponding [feature file](features/README.md).

## Evidence

Store all proof artifacts under `artifacts/verify-jiuka/<RUN_ID>/` (create the directory before launching). Every proof must:

1. Exercise the real user path (no internal state setters or test-only endpoints).
2. Capture **both** the user action and the resulting observable state (before/after `take_snapshot` text + `take_screenshot` PNGs with the app identity visible).
3. For automated test or rules proofs, save the exact command, stdout, stderr, and exit code.
4. Record any unmet preconditions (for example, missing live Firebase project credentials blocking Firestore data or real Google OAuth popup) honestly as a blocked/unverified step rather than weakening the journey.

## Cleanup

Tear down only the server process started by this run. **Never** kill by process name, and **never** delete `artifacts/verify-jiuka/<RUN_ID>/`:

```powershell
$serverPid = Get-Content artifacts/verify-jiuka/$RUN_ID/server.pid
Stop-Process -Id $serverPid -Force -ErrorAction SilentlyContinue
```
