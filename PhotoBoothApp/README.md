# VIVITOK Photo Booth (Phase 1)

Native SwiftUI iPad kiosk shell: manual capture → per-slot retake → template composite → stub share/feedback.

## Open in Xcode

1. Open `PhotoBoothApp.xcodeproj`.
2. Select your **Development Team** under Signing & Capabilities for the PhotoBoothApp target.
3. Choose a physical **iPad** as the run destination (front camera required).

If you add or move source files, regenerate the project:

```bash
python3 scripts/generate_xcodeproj.py
```

## Run on a physical iPad

1. Connect the iPad via USB and trust the Mac.
2. Build & Run (⌘R). Grant **Camera** when prompted.
3. At attract, tap **Tap to Start** — a new `sessionId` (UUID) is created for the guest session.
4. **Live capture:** mirrored preview, safe-frame guide, **Tap to Snap**; 3-second countdown lives under `capturing` (not a top-level state). Exposure, focus, and white balance lock before each still.
5. Capture all four slots (sample 4-up template), then **Edit review:** tap a slot region to retake only that photo.
6. **Looks Good** → stub **Share** → **Done** → **Feedback** → **Finish** returns to attract.

## Kiosk

- `UIApplication.shared.isIdleTimerDisabled = true` is set at launch (`KioskSettings`).
- For events, enable **Settings → Accessibility → Guided Access** (or MDM Single App Mode) so guests cannot leave the app.

## Bundled template

- `Templates/Resources/sample_template.json` — 1200×1800 canvas, four slots.
- `Templates/Resources/sample_overlay.png` — transparent PNG frame drawn on top during compositing (`TemplateCompositor`, off main actor).

## Phase 1 boundaries

No Vision auto-capture, voice, filters/editor, silent print, or QR upload — see `docs/requirements.md` §6.