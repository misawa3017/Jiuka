# Explore events

Explore events lets guests and signed-in users browse upcoming basketball and badminton events on `/`, filter by sport, exact district name, or date, and navigate to sign in.

## Sub-features

- `explore-load` renders the public `找打球場次` screen with filter controls and guest login button.
- `explore-filter-sport` filters upcoming events by `全部`, `籃球`, or `羽毛球`.
- `explore-filter-district` filters by exact district text via `地區（完全相同）` and `搜尋地區`.
- `explore-filter-date` opens the date picker via `任何日期` and clears it with `清除日期`.

## How to get to it (user POV)

- Open `http://127.0.0.1:4175/` in the browser.
- Return to `/` after signing in or backing out of `/login` or `/event/:id`.

## Driving it with Chrome DevTools MCP

Preconditions:

- Jiuka Web is healthy at `http://127.0.0.1:4175/` and Doctor passes.
- User is unauthenticated (guest state).

- **Open explore page.** Navigate to `http://127.0.0.1:4175/` with `navigate_page` and enable Flutter semantics if needed. Run `take_snapshot`. The page shows heading/title `找打球場次`, filter controls `運動`, `地區（完全相同）`, `任何日期`, and button `Google 登入`.
- **Filter by sport.** Click the `運動` dropdown and select `籃球` (or `羽毛球`). Run `take_snapshot` and verify the selected value updates.
- **Filter by district.** Fill `地區（完全相同）` with `台北市大安區` and click `搜尋地區`. Verify the query refreshes for that district.
- **Filter by date.** Click `任何日期`, pick a date in the date picker dialog, and confirm. Verify the button label updates to `yyyy/MM/dd` and `清除日期` appears.
- **Proof.** Capture `take_snapshot` and `take_screenshot` into `artifacts/verify-jiuka/<RUN_ID>/explore-events/` showing both the initial screen and the filtered state.

## Gotchas

- District search in `ExploreScreen` is an exact-match Firestore query (`地區（完全相同）`), not a substring search.
- When running with demo Firebase `--dart-define` values (no live Firestore project), the event list will report a load error or empty state instead of seeded events. Report that unmet precondition rather than claiming event cards were verified.
- Flutter Web requires activating the accessibility placeholder (`flt-semantics-placeholder`) before `take_snapshot` exposes semantic labels.
