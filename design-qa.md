# Revisit visual refresh — 2026-11-07

**Source:** `C:/Users/USER/AppData/Local/Temp/codex-clipboard-471cdf1b-18bc-4cf7-98f5-2129f65b3160.png` (1417×640 supplied image).

**Implementation:** `build/design/desktop.png` (1280×800), `mobile.png` (360×800), `large-text.png` (640×480, 200% text), and `dark.png` (1280×800), all at one logical pixel per image pixel. Regenerate with `flutter test --no-pub --reporter expanded test/ui/design_preview_test.dart --dart-define=REVISIT_DESIGN_CAPTURE=true`.

These are actual rendered production Flutter widgets backed by a disposable in-memory SQLite fixture. The three example records exist only in the tests. They are not inserted into the user's library. Browser/native integration is disabled in these fixture captures; its live status is checked separately in the Windows app.

## Comparison scope and evidence

The supplied reference and the desktop/mobile/dark captures were opened together in the same comparison input. The source includes a laptop frame and an unrelated product catalog. Comparison uses its inner white application region (approximately x160–1220, y102–627), without treating the frame, promotional navigation, shoes, or source copy as Revisit requirements. Source content is cropped at the bottom, while Revisit's 1280×800 view is complete. No pixel-exact match or identical viewport is claimed: the authorized task is a visual adaptation of the existing functional application.

The 1280×800 full-view image exposes the typography, small labels, icons, borders, and controls clearly enough for inspection; a separate magnified crop was unnecessary. Mobile and 200% text are additional Revisit requirements absent from the reference.

## Findings and iterations

1. Initial implementation: desktop captured the requested white/blue/green style, but wide filter rows were stacked and wasted vertical space. Initial fixture screenshots also rendered Material icons as missing glyphs. Corrected the responsive filters and loaded Flutter's actual Material Icons font in the capture test. Post-fix `desktop.png` shows working icons and side-by-side filters; mobile retains stacked controls.
2. Existing regressions found an oversized header at 200% text, an empty-state lazy-layout visibility issue, and activation failures hidden inside a tooltip. Header auxiliary labels now collapse at enlarged text; the empty message belongs to the first library section; receiver/processing text stays visible, with full notification details in an explicit dialog. Existing 200% and activation assertions pass. The widget tap helper now waits for the layout scheduled by `ensureVisible` and additionally requires a hit-testable target; no assertion was removed.
3. Post-fix combined reference/implementation comparison: no actionable P0/P1/P2 visual differences within the adaptation scope. The library uses functional cards rather than a static catalog image. Dark and compact layouts are intentional product adaptations.

## Required fidelity surfaces

- **Typography:** bundled Manrope provides heavy geometric headings and quieter body text. Source font identity is not claimed. Revisit's own tagline replaces marketing copy; desktop heading is 46 logical pixels, weight 800, compact line height. Library titles remain readable and long titles truncate to two lines, with full text in details.
- **Layout:** floating rounded header, roomy left introduction and right white content panel reflect the reference. Desktop card density improves with inline filters. Smaller/shorter windows and large text emphasize scrollable controls; no fixed-height text containers are used.
- **Color:** dark navy text, vivid blue actions, mint/green accents, and restrained borders follow the source. Priority is communicated with text as well as color. Dark mode uses solid dark surfaces and light text; it does not invert the background image.
- **Images/icons:** locally bundled generated perspective-grid backdrop preserves the source's spatial direction without copying its brand or shoe artwork. It is sharp at the inspected viewport. Real Material icons render in both captures and release builds; no faux icon drawings are used.
- **Copy/state:** all controls use Revisit language. Counts derive from SQLite. Empty/loading/error states and integration limitations are real. The reference's commercial navigation and product claims are omitted because they are not application functions.

## Interaction and accessibility evidence

All 121 automated Flutter tests passed, including the existing capture/edit/delete/snooze/failure/keyboard flows and four new rendered-theme tests. Existing 200% text tests cover 360×640, 640×480 and 1100×700. The native Windows on-disk bookmark workflow passed save/edit/snooze/reopen/completion/deletion. No full screen-reader or physical Android audit is claimed.

The final Windows release was launched through Computer Use and observed in the foreground. Its 1266×713 captured window displayed the new header/introduction, real count of 10 persisted bookmarks, functional library controls, priority cards, and truthful listening status. It followed the user's system dark appearance. The first capture included a transient unrelated desktop overlay; it was not used as Revisit evidence. A fresh capture after activating Revisit showed the application correctly. A subsequent dialog click was rejected because user input was detected; no successful manual dialog interaction is claimed. The release screenshot is inline tool evidence, not a saved image file. The reproducible fixture captures above remain the shareable visual artifacts.

## Implementation checklist

- [x] Local typography, backdrop and shared theme.
- [x] Functional responsive library and actual counts.
- [x] Light/dark and enlarged-text checks.
- [x] Existing behavior regressions and Windows native workflow.
- [x] Observe final release app after build.

**final result: passed**

Remaining gaps: physical Android visual inspection, full screen-reader audit, and a manual trial of the connection-details dialog. The live browser acceptance matrix remains separate from this presentation change.
