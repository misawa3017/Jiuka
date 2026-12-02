# Jiuka verification map

This directory is the maintained source for verifying the user-facing behavior of **Jiuka 揪咖**. Read this index before driving the app, then follow the matching feature file.

## Baseline preconditions

- Build `build/web` with `--dart-define` Firebase Web options and serve it at `http://127.0.0.1:4175` via an isolated server process.
- Create `artifacts/verify-jiuka/<RUN_ID>/` for proof outputs and `server.pid`.
- Run the **Doctor** check in `SKILL.md` and confirm HTTP 200 and `Jiuka` title before driving.
- Never drive an instance not started by the current verification run.

## Driving conventions

- Start every browser recipe from `http://127.0.0.1:4175/` unless its preconditions specify a deep link.
- Prefer Flutter Web semantic/ARIA handles from Chrome DevTools MCP `take_snapshot` over pixel coordinates.
- Treat quoted labels and route paths literally.
- Do not remove proof artifacts during cleanup.

## Proof and skip reporting

- Capture the action and the resulting state, not only the final screen.
- UI proof includes a Chrome DevTools MCP `take_snapshot` output and `take_screenshot` PNG showing the app identity (`Jiuka 揪咖` or `找打球場次`).
- CLI/test proof includes the command, stdout, stderr, and exit code.
- Report an unreachable path (such as real Google OAuth or unseeded Firestore queries when running with demo defines) with the attempted action and the unmet precondition. Never mark a skipped path as verified.

## Features

- [Explore events](./explore-events.md) covers guest browsing, sport dropdown, district search, and date filter on `/`.
- [Login redirect](./login-redirect.md) covers guest-to-login navigation, protected route redirect (`/create-event`, `/my-events`, `/groups`), and safe `from` return handling.
- [Event detail](./event-detail.md) covers `/event/:id` deep-link rendering, cost display, and join/login prompt states.
- [Create event](./create-event.md) covers `/create-event` auth guard, form fields, and client-side validation.
