# VIVITOK Photo Booth

Native SwiftUI iPad kiosk: capture, Vision auto-capture, editor/filters, session-scoped voice, reviews, silent AirPrint, and group QR sharing.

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
2. In Xcode, set **Signing & Capabilities → Team** on the PhotoBoothApp target, then select your **iPad** as the run destination (not Simulator).
3. Build & Run (⌘R). Grant **Camera**, **Microphone**, and **Speech Recognition** when prompted.
4. Mount the iPad in the booth orientation (usually **landscape**). The app supports landscape and portrait; the live preview and captures follow device rotation.
5. At attract, tap **Tap to Start** — a new `sessionId` (UUID) is created for the guest session.
6. **Live capture:** mirrored preview, safe-frame guide, **Tap to Snap**; spoken **Smile → 3 → 2 → 1** then shutter on every capture (touch, voice, or auto-capture). Countdown UI tracks the spoken ticks under `capturing` (not a top-level state). Exposure, focus, and white balance lock before countdown.
7. Capture all slots for your template, then **Review:** select a slot to **Retake** or **Edit** (optional).
8. **Looks Good** → **Round complete** (take more layouts or continue) → **Print & Share** (one QR per visit, select layouts to print, session print budget) → **Done** → **Feedback** → **Finish** returns to attract.
9. Session setup **pose** step is a **swipe gallery** of cue photos (not a single-pose picker).

Simulator uses a **placeholder camera** when no AVFoundation device exists; use a **physical iPad** for real camera, mirroring, and rotation behavior.

## Kiosk

- `UIApplication.shared.isIdleTimerDisabled = true` is set at launch (`KioskSettings`).
- For events, enable **Settings → Accessibility → Guided Access** (or MDM Single App Mode) so guests cannot leave the app.

## Event content library (Files app)

On first launch the app seeds **`Documents/BoothContent/`**, visible in **Files → On My iPad → VIVITOK Booth → BoothContent**. Operators can copy manifests, templates, poses, and stickers there without Xcode. After editing files while the kiosk is **idle**, open Admin → **Reload from Files**.

**Admin → Manage events…** runs the on-device **Event Setup** wizard (create/edit events, import overlays/poses/stickers, layout presets, reindex). See [admin_event_wizard.md](../docs/admin_event_wizard.md).

Layout: `events/{eventId}/manifest.json`, shared `templates/`, `poses/`, `stickers/`, plus optional per-event subfolders. See `docs/event_manifest_schema.json`.

Legacy installs under Application Support are migrated once on upgrade.

## Bundled template

- `Templates/Resources/grid_4x6_sample.json` — 1200×1800 canvas, four slots (`grid_4x6_*` naming).
- `Templates/Resources/sample_overlay.png` — transparent PNG frame drawn on top during compositing (`TemplateCompositor`, off main actor).

## Voice (Phase 4)

After **Tap to Start**, the app plays a chime, speaks a welcome using the event display name, and listens for on-device commands (Anker USB mic preferred). During capture, say **snap**, **capture**, **take photo**, or **ready** to trigger the same spoken countdown as **Tap to Snap**. **Back** / **Cancel** apply during session setup only; there is no Cancel during live capture (`framing`–`reviewEdit`). Spoken prompts on **Nice shots!** (yes/no for another round) and **feedback** (thank you + rating). Rental contact copy is edited in Admin → Event Setup → **Rental contact (attract screen)** (`rentalContactInfo` in the manifest). The listening pill shows **Listening** vs **Mic paused** during TTS, capture, and print. Toggle voice in Admin → **Voice commands**.

Run parser unit tests: **⌘U** (scheme includes `PhotoBoothAppTests`).

## Print & sharing (Phase 5)

- **Share** exports edited slot JPEGs + composite, enqueues SQLite-backed uploads, and shows one QR to `EventConfig.galleryBaseURL` + `sessionId`.
- Configure R2/S3 via empty `PhotoBoothObjectStorage*` keys in `Resources/Info.plist` (never commit secrets). Optional `PHOTOBOOTH_SIMULATE_UPLOADS=1` for simulator drain tests.
- **Admin:** printer URL (`ipp://…`), test print, pending upload count.
- Static gallery scaffold: `../web-gallery/` (`/s/:sessionId` via `_redirects`).