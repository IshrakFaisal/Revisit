# Bookmark list UI — Slice 1, 2026-11-14

## 1. Completed and verified

### Repository discovery (before editing)

- Git root: `D:\Codex Projects\Revisit`; branch `main`, starting commit `8961584`. Existing untracked `.agents/` and `skills-lock.json` came from the earlier skill installation and were preserved.
- Flutter 3.47.9 / Dart 3.13.7, Material widgets, Drift/SQLite local storage, `url_launcher`. No PHP, server-side templates, root npm application, Tailwind or CSS application layer.
- Run from the existing checkout with `. ./tool/use-local-toolchain.ps1`, then `flutter run -d windows --no-pub`. The documented reversible `subst S: 'D:\Codex Projects'` alias avoids spaces in Flutter native-hook paths. It was created for this task and retained for local development. No SDK installation or permanent PATH change was made.
- UI: `lib/ui/revisit_app.dart` contains the library/cards/filter/sort; `bookmark_editor.dart` contains add/edit; `bookmark_details.dart` contains view/open/edit/delete/snooze/complete; `revisit_theme.dart` contains the existing app theme and library introduction/badges; `windows_integration_status.dart` shows connection state. Browser extension markup/scripts live under `companion/chrome/` and are separate from the app's library.
- Existing screens: bookmark library, add/edit form, details, deletion/discard confirmations and connection details. Existing discovery controls: priority filter and newest/priority sorting. There is no text search, tags/folders, authentication or separate settings screen.
- Read AGENTS.md, README, product/architecture/quality/plan documents, manifests, library implementation and existing UI tests. Used `git status`, `git log`, `rg --files`, `rg -n` and `Get-Content` to establish this scope.

### Implemented behavior

Native Dart design tokens replace scattered library styling values because CSS cannot style Flutter widgets. `LibraryDesign` supplies colors, spacing, radii, typography, shadows and transitions. Colors inherit the existing Material palette; a library-only darker green fixes small-text contrast. Application-wide theme declarations, form/detail styling and dependencies are unchanged.

Cards emphasize title, domain/original URL, intention, and real priority/trigger/status metadata. Titles truncate at two lines; original URLs truncate at one line. Full values remain in the existing detail view. A chevron indicates that selecting a card opens details. The empty state contains New bookmark; an empty priority-filter result offers Clear filter. No search or invented tags were added.

`LibraryControlFrame` provides stable-size focus, hover and pressed borders/backgrounds without adding Tab stops or changing child actions. Selected cards retain a distinct tint. Cards suppress the default grey Material focus wash so text keeps the measured contrast. Existing system dark appearance remains supported; no new dark-mode setting or redesign was added.

### Commands and actual output

Flutter commands ran from `S:\Revisit` after `. ./tool/use-local-toolchain.ps1`. Complete logs are in ignored `build/slice1-*.log`; excerpts below are actual terminal output, not promised checks.

| Command | Actual output/result |
| --- | --- |
| `flutter --suppress-analytics --version` | `Flutter 3.47.9 • channel stable`; `Tools • Dart 3.13.7 • DevTools 2.60.0` |
| `flutter --suppress-analytics devices` | `Found 3 connected devices:` Windows, Chrome, Edge; no Android device |
| `dart format lib/ui` | `Formatted 6 files (4 changed) in 0.23 seconds.` |
| `dart format test/ui/library_design_test.dart` | `Formatted 1 file (1 changed) in 0.03 seconds.` |
| `dart format --output=none --set-exit-if-changed lib test integration_test` | Final: `Formatted 40 files (0 changed) in 0.20 seconds.` |
| `flutter --suppress-analytics analyze --no-pub` | Final: `No issues found! (ran in 8.2s)` |
| `flutter --suppress-analytics test --no-pub --reporter expanded test/ui/revisit_app_test.dart test/ui/design_preview_test.dart` | Initial existing UI checks: `00:08 +23: All tests passed!` |
| `flutter --suppress-analytics test --no-pub --reporter expanded test/ui/library_design_test.dart --dart-define=REVISIT_SLICE1_CAPTURE=true` | Final: `00:05 +10: All tests passed!` |
| `flutter --suppress-analytics test --no-pub --reporter expanded` | Final: `00:10 +131: All tests passed!` |
| `flutter --suppress-analytics test --no-pub --reporter expanded integration_test/bookmark_workflow_test.dart -d windows` | `Building Windows application... 37.6s`; `√ Built build\windows\x64\runner\Debug\revisit.exe`; `00:11 +1: All tests passed!` |
| `flutter --suppress-analytics build windows --release --no-pub` | `Building Windows application... 41.9s`; `√ Built build\windows\x64\runner\Release\revisit.exe` |
| `./tool/check-windows-package.ps1 -BuildDirectory build/windows/x64` | `PASS: complete local Windows bundle at S:\Revisit\build\windows\x64\runner\Release; no Program Files install rule.` |
| `flutter --suppress-analytics build apk --release --android-project-arg=kotlin.incremental=false` | `Running Gradle task 'assembleRelease'... 168.6s`; `√ Built build\app\outputs\flutter-apk\app-release.apk (56.1MB)` |
| `git diff --check` | Passed, no whitespace errors |
| `git diff --exit-code -- lib/data lib/domain lib/application lib/platform lib/ui/bookmark_editor.dart lib/ui/bookmark_details.dart pubspec.yaml pubspec.lock android windows companion` | Exit 0: protected scope unchanged |
| `rg -n 'Color\(|EdgeInsets.*[0-9]|SizedBox.*[0-9]|fontSize: [0-9]|circular\([0-9]|spacing: [0-9]' lib/ui/revisit_app.dart lib/ui/windows_integration_status.dart` | No matches (rg exit 1 means no matches); no inline color/spacing/radius/font literals in those components |

Android uses the previously documented process-only `GRADLE_OPTS=-Dorg.gradle.project.kotlin.incremental=false`. No packages were added or upgraded.

The Android build completed with the existing warning: `This version only understands SDK XML versions up to 3 but an SDK XML file of version 4 was encountered.` This did not fail compilation. The APK uses the existing development signing and was not installed on a device. The dependency lockfile remains unchanged.

The first new-test run passed eight cases and failed two: header accent contrast was 4.31:1; the keyboard test incorrectly assumed the card was the final Tab stop in the two-pane desktop reading order. The green token was corrected. The test now verifies all four unique Tab stops, then continues with Tab until the card is focused and asserts Enter opens details. No existing assertions were removed, silenced or weakened. Visual review also caught the native grey focus overlay; cards now use the explicit state tokens instead. Final captures were regenerated after these corrections.

Actual contrast output:

```text
Light library contrast: body/normal=17.00:1, secondary/normal=5.35:1, body/hover=15.94:1, secondary/hover=5.02:1, body/pressed=14.93:1, secondary/pressed=4.70:1, body/selected=15.43:1, secondary/selected=4.86:1, priority/low=5.40:1, priority/medium=6.62:1, priority/high=5.79:1, accent/header=5.56:1, button=7.30:1; focus=7.30:1
```

### Acceptance and visual checklist

Manual visual inspection below means opening and examining PNGs rendered from the real production widgets with disposable SQLite fixtures. It is distinct from interacting with an unlocked Windows session or physical Android device.

| Criterion | Status and evidence |
| --- | --- |
| All list styling uses CSS variables | Not applicable literally: Flutter has no CSS layer. **PASS for native equivalent:** library components consume `LibraryDesign`/existing Material theme; source scan above found no inline literals. |
| Body ≥4.5:1 and large text ≥3:1 | **PASS:** automated relative-luminance calculations above; lowest tested text pair 4.70:1, large heading 17.00:1. Focus ring 7.30:1. |
| No horizontal scrolling at 360 px | **PASS:** geometry assertions, no horizontal Scrollable, no Flutter overflow exception; visually inspected `build/slice1/long-360.png`. |
| Responsive at 360/768/1280 | **PASS:** all three layout tests and inspected `long-360.png`, `long-768.png`, `long-1280.png`. These use logical pixels at density 1. |
| 200-character title / 300-character URL | **PASS:** exact lengths asserted; both remain within viewport bounds and visibly ellipsize; opening details exposes the full SelectableText URL. |
| Every library interactive control reachable by Tab with visible focus | **PASS in widget tests:** New, filter, sort and card each reached once at all widths with asserted 2 px focus border; Enter opens details. Clear filter, empty New and connection details are keyboard-activated in separate tests. Existing keyboard and retry behavior regressions pass. Inspected focused captures at 360 and 1280. Live Windows checks also passed for the available empty-library controls, as detailed below. |
| Hover / pressed / selected feedback | **PASS:** pointer-event tests assert distinct backgrounds, unchanged card bounds, selected state; rendered focus ring inspected after removing the grey wash. |
| Empty and no-results messages + CTAs | **PASS:** inspected `empty-360.png` and `no-results-360.png`; keyboard opens the actual editor and Clear filter restores the real fixture record without changing storage. No-results is the existing priority filter, not nonexistent text search. |
| Existing functionality retained | **PASS within executed tests:** all original 121 tests plus 10 new cases; real Windows on-disk save/edit/snooze/reopen/complete/delete workflow. Open-link success/false/exception and unchanged record fields are covered by existing adapter tests. Text search does not exist. No fresh real-browser opening test is claimed. |

### Live Windows follow-up

The initial visual check encountered the Windows lock screen and stopped. After the user asked to finish and continued the task, fresh Computer Use observations showed the unlocked desktop and the actual release executable at `D:\Codex Projects\Revisit\build\windows\x64\runner\Release\revisit.exe`.

The real library was empty: both counts were zero and the screen displayed “No bookmarks saved” with its New bookmark action. Screenshots showed the existing system dark appearance in a normal window and then maximized at 1920×1080. No fixture records were added to the user's database.

| Live action/check | Observed result |
| --- | --- |
| `sky.list_windows()` and `sky.get_window_state({window, include_screenshot: true, include_text: true})` | Targeted the running Revisit release window; screenshot and accessibility tree showed the real empty library. |
| `sky.press_key({window, key: 'Tab'})`, then `Return` on Connection details | Visible focus ring; the actual connection dialog opened. |
| `sky.press_key({window, key: 'Escape'})` | A subsequent fresh observation confirmed the dialog closed and focus returned. |
| Tab to New bookmark, then Return | Visible button focus ring; the existing bookmark editor opened. |
| Tab through Back to the URL field | Visible focus on the Back action and URL input. The example URL was placeholder text; no text was entered. |
| Shift+Tab to Back, then Return | Fresh accessibility and screenshot observations confirmed return to the library, with New bookmark focused and both counts still zero. |

Each action was followed by a fresh observation. One attempted accessibility-index click on Back was rejected because its element was no longer in the cached state; refreshing and using keyboard navigation completed the return. No successful click is claimed for that rejected attempt. No record was saved, edited or deleted, and Revisit was left open on the library.

These checks establish live rendering and keyboard operation of the available empty-library controls. Populated cards, sorting and filtering remain covered by the automated tests and inspected widget captures above; the empty live library did not expose those controls for manual testing.

### Every changed file

| File | Reason |
| --- | --- |
| `lib/ui/library_design.dart` | Single library token layer and focus/hover/pressed presentation wrapper. |
| `lib/ui/revisit_app.dart` | Tokenized library/header/cards, URL truncation, action states and empty/filter CTAs. |
| `lib/ui/revisit_theme.dart` | Library introduction and priority badges consume the tokens; global ThemeData stays unchanged. |
| `lib/ui/windows_integration_status.dart` | Existing library status uses tokens and gets a keyboard focus frame. |
| `test/ui/library_design_test.dart` | Ten layout, long-text, contrast, keyboard, pointer and state-action regressions; optional reproducible PNGs. |
| `docs/product.md` | Record actual library behavior and scope exclusions. |
| `docs/architecture.md` | Document Flutter-native tokens and interaction boundary. |
| `docs/plan.md` | Record Slice 1 scope without advancing another milestone. |
| `docs/quality.md` | Link measured Slice 1 evidence and regression scope. |
| `docs/ui-slice-1.md` | This discovery, verification and limitations report. |

## 2. Completed but unverified

Populated library cards, sorting and filtering were not exercised manually in the live Windows session because its library was empty. Their automated and rendered evidence is recorded above; no live populated-library result is claimed.

Physical Android launch/touch interaction and a full screen-reader audit were not performed; Flutter device enumeration listed no connected Android device. Hosted CI and real browser link/notification journeys were not rerun for this list-only task.

## 3. Not done / deferred

- Literal CSS variables, HTML markup and daisyUI: not applicable to the existing Flutter UI; no CSS package or framework was introduced.
- Text search, tags, folders and authentication: absent before this task and not added.
- Form/settings/detail redesign, routing/form-handling changes, database/schema/backend changes and new dependencies: not done, per scope.
- New dark mode: not built; existing system-theme support retained.
- Further slices and prior live browser-integration acceptance gates: deferred to separate tasks.

## 4. Risks and assumptions

The framework-preservation requirement was interpreted as authorizing the native Dart equivalent of CSS tokens, and this adaptation was reported before editing. Priority-filter no-results is the only real no-results flow available. Contrast measurements cover the light library palette/state surfaces, not a claim of full WCAG compliance across other screens or OS settings. Screenshot fixture data is confined to tests; no fixture bookmarks were inserted into the user's library. The existing untracked skill files remain outside this feature commit.
