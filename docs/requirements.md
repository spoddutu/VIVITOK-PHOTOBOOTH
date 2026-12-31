# Custom iPad Photo Booth — Requirements Specification

| Field | Value |
| --- | --- |
| **Target setup** | Option 1: iPad (USB-C) + Powered USB-C Hub + Anker PowerConf S330 |
| **Hardware enclosure** | VIVITOK Selfie Stand Photobooth + Kodak 6×4 Photo Printer |
| **Platform** | Native iPadOS 17+ (Swift 5.9+, SwiftUI, MVVM with `@Observable`) |
| **Architecture reference** | [architecture.md](./architecture.md) |
| **Template schema** | [template_schema.json](./template_schema.json) |

---

## 1. Hardware & Wiring Requirements

| Component | Role | Connection / notes |
| --- | --- | --- |
| iPad (USB-C) | Host, display, and camera | Mounted inside the VIVITOK head; locked in Guided Access or Single App Mode |
| Powered USB-C hub | Power delivery + peripheral routing | Minimum 60W PD pass-through for continuous charging during multi-hour events |
| Anker PowerConf S330 | External mic + speaker | USB-C to hub; echo-cancelled voice pickup and spoken prompts |
| Kodak 6×4 Photo Printer | Physical print output | **Primary (v1):** Wi‑Fi AirPrint. Alternate: USB/Ethernet via hub if supported; borderless 4×6 and 2×6-cut prints |
| VIVITOK ring light | Continuous lighting | Powered independently in the stand; exposure and white balance lock per capture |

---

## 2. Functional Requirements

### A. Guest-facing modes & attract screen

- **Attract mode (`idle`):** Full-screen looping video or branded event graphic (birthday, Half Saree, Sweet 16, graduation, etc.) with a large **Tap to Start** control. Show the active event **display name** and **photobooth rental contact** (`rentalContactInfo` in the event manifest, with a kiosk default when unset). **No** wake-word UI, wake-phrase indicator, or always-on listening on attract — mic stays idle until the guest taps Start.
- **Session setup (after Tap to Start, before live camera):** Configurable per event via an **event manifest** (see §2.D). Touch and session-scoped voice apply at each step that is shown. Steps auto-skip when the event does not offer a choice (see table below). On Start: create `sessionId`, play session chime, start voice when enabled; **do not** start the camera or Vision until setup completes and the app enters `framing`.
  1. **Capture mode** — which capture pattern the guest wants.
  2. **Template** — frame/overlay layout for the chosen mode (filtered from templates preloaded for the event).
  3. **Pose inspiration** — optional **paged gallery** of reference photos (swipe + optional spoken hint). Guests browse cues, then tap **Continue to photos**; they do **not** lock in a single pose for the session. Distinct from Vision **hand-pose** auto-capture triggers in §2.B.

| Step | Show picker when | Auto-proceed when |
| --- | --- | --- |
| Capture mode | Event enables **2+** capture modes | **0–1** mode: use the sole enabled mode or event default |
| Template | **1+** templates listed for the chosen capture mode | **0** listed: use the event’s **default template** for that mode (bundled fallback — must be defined in manifest); no template picker |
| Pose gallery | **1+** pose images configured for the event | **0** poses: skip step |

- **Capture mode values (v1 still layouts + optional animation):**
  - **Single 4×6** postcard (`single_4x6`)
  - **Multi-shot strip** — 2×6 dual strip (`strip_2x6`) or 4×6 three–four frame grid (`grid_4x6`)
  - **Boomerang** (`boomerang`) — ~2 s front-camera clip → forward + reverse H.264 MP4; QR/share only (no template overlay, no print)
  - **GIF** (`gif_loop`) — same clip → optimized animated GIF for download; QR/share only
- **Animated mode defaults:** 2.0 s record after countdown; GIF max width 640 px at ~12 fps; boomerang MP4 max width 720 px; encode off main actor; review is **Retake** / **Looks Good** only (no per-slot edit, filters, stickers, or print). Mixed sessions may include both still layouts and animated rounds under one `sessionId`.
- **Live mirror preview:** Horizontally mirrored front-camera feed with safe-frame guide overlay — shown only in `framing` and `capturing` after session setup completes.

### B. Hands-free auto-capture & vision pipeline

- **Face detection** (`VNDetectFaceRectanglesRequest`): Detect one or more faces inside the safe zone; ignore background guests whose face height is less than ~10–12% of frame height.
- **Readiness & stillness debounce:** Detected faces must move less than ~2–3% of frame width over 0.8–1.2 seconds before countdown.
- **Optional triggers:**
  - Hand gesture (`VNDetectHumanHandPoseRequest`, e.g. peace sign or open palm)
  - Manual **Tap to Snap** (always visible; fallback for harsh lighting or masks)
- **Exposure & focus lock:** Lock `AVCaptureDevice` focus, exposure, and white balance before countdown so the ring light does not flicker mid-burst.

### C. Session-scoped voice & touch parity (Anker PowerConf S330)

**Engineering rules (always apply):** Support **both** touch and session-scoped voice at every active stage after the guest taps Start. Voice recognition starts on Start, ducks/pauses during TTS, shutter, and print, and stops cleanly on session end or timeout. Do not block the main actor with recognition or synthesis work beyond UI binding.

- **Audio session** (`AVAudioSession`): `.playAndRecord` and `.defaultToSpeaker`; route to USB Anker when connected; fallback to iPad mic/speaker on disconnect.
- **Session-scoped listening:**
  - **Start on tap:** Create `sessionId`, play a short chime, speak a short welcome using the event **display name**, then enter `LISTENING_ACTIVE`.
  - **Duck / pause:** Pause or duck `SFSpeechRecognizer` during `AVSpeechSynthesizer` speech, 250–400 ms post-TTS cooldown, shutter, and printing.
  - **Teardown:** Stop recognition and release audio focus on Done, session timeout, or admin exit.

| Stage | Touch | Voice (session-scoped) | Guardrail |
| --- | --- | --- | --- |
| Attract / `idle` | Tap Start | **None** — mic off | No wake word on attract |
| Session setup | Mode / template / pose tiles; Back; Cancel | Mode, template, and pose names or “option one/two”; “Back”; “Cancel” | Only options **offered this session** are valid; skipped steps need no phrases |
| Framing & capture | Tap Snap only (no Cancel) | “Take photo,” “Snap,” “Ready” | No Back/Cancel once live capture begins (`framing` through `reviewEdit`); pause recognition during countdown/shutter; layout fixed for session after template pick |
| Review & retake | Tap frame to retake | “Retake slot 2,” “Looks good,” “Next” | No session Back/Cancel; confirm before discarding a shot |
| Edit & filters | Sliders, filter pills, Auto Enhance | “Black and white,” “Auto enhance,” “Undo” | Touch primary for fine sliders |
| Round complete | More photos / share | “Yes” / “more photos” vs “no” / share phrases | Spoken prompt: try more photos; same `sessionId` on yes |
| Print & QR share | Print, copies, Done | “Print,” “Print one more,” “Finish” | Guard against duplicate print spam |
| Feedback | Stars, tags, Finish | “Five stars,” “Done” | Spoken: thank you + leave a rating; 10–15 s auto-reset to IDLE |
- **Visual feedback:** Pulsing listening indicator / live command pill when the mic is active. Touch wins on conflict with voice.

### D. Template engine & image compositing

- **Event manifest (per event):** Bundled JSON (or admin-selected file) keyed by `eventId`. Defines display name, optional **rental contact** for attract, gallery URL, enabled **capture modes**, **template catalog** (layout file name, `captureMode`, display name, voice aliases), optional **pose catalog** (image asset, title, optional TTS text, voice aliases), and **defaults** when lists are empty or singular. **Multiple catalog entries may share the same `captureMode`** (e.g. several postcard frames under `single_4x6`); the template picker lists only entries for the mode the guest chose. Loader validates defaults and naming consistency for each catalog entry.
- **Template layout schema:** Each template JSON defines canvas size (e.g. 1200×1800 px for 4×6 at 300 DPI), photo slot geometry (`x`, `y`, `width`, `height`, `rotation`), `captureMode`, and overlay asset paths — see [template_schema.json](./template_schema.json). **Naming:** layout files use `{captureMode}_{variant}.json`; `templateId` in the JSON uses the same `{captureMode}_` prefix (e.g. `single_4x6_classic.json` / `single_4x6_classic`). The in-file `captureMode` must match the manifest catalog row and the filename prefix.
- **Transparent PNG overlays:** Custom 4×6 and 2×6 overlays composited over cropped guest photos on-device (Core Graphics / Core Image) in **< 200 ms**. The active template is chosen during session setup, not at attract.
- **Branding & event profiles:** Multiple event presets stored locally; operator selects **active event** in admin (guest flow uses that manifest for setup catalogs and defaults).

### E. Review, retake & on-device editing

- **Composite review first:** After all slots are captured, show the full template composite. Editing is **optional** — guest taps **Edit** (per selected slot) or **Looks Good** to continue without changes.
- **Per-frame retake:** Select a slot on the composite, then **Retake** to re-shoot that frame only.
- **Per-slot edit (Camera-style UI):** Full-bleed photo with **Adjust** / **Filters** / **Crop** tools, **Cancel** / **Done** — edits are stored per slot and applied when compositing.
- **Content library resolution:** Template layouts and overlay PNGs resolve `events/{eventId}/templates/` then shared `templates/`. Pose images resolve `events/{eventId}/poses/` then shared `poses/`. Stickers resolve `events/{eventId}/stickers/` then shared `stickers/`. Same filename in the event folder overrides the shared pool for that active event.
- **Full-composite stickers (optional, per event):** On the template preview, **Stickers** opens a manifest-driven tray of transparent PNGs. Guests drag, pinch, and rotate stickers on the full canvas (above photos, below the template overlay). Catalog, enable flag, and limits come from the event manifest.
- **Manual adjustments:** Non-destructive Core Image sliders/toggles — brightness, exposure, contrast, warmth, vignette; **crop/re-center** (pinch zoom + drag) locked to slot aspect ratio.
- **Auto Enhance:** One-tap `CIImage.autoAdjustmentFilters()` for ring-light shots.
- **Session timeout:** Configurable review/edit timer (Admin: 30–90 s, optional disable) with countdown warning (composite review and per-slot edit). On expiry: auto-save the layout (captures, committed per-slot edits, stickers), spoken hint “Time’s up — your photos are ready”, then **Nice shots!** (`roundComplete`). Uncommitted in-slot edits are discarded (same as Cancel). Timer applies only when **post-capture edit** is enabled in Admin; when edit is off, guests stay on review until **Looks Good** or **Retake** (stickers remain available).
- **Post-capture edit (Admin):** Operators may disable per-slot **Adjust / Filters / Crop** and the review/edit timer. **Retake**, composite preview, and **Stickers** stay available when edit is off.

### F. On-device filters & artistic styles (cloud AI deferred)

- **Core Image filters (< 50 ms):** Thumbnail strip — Noir, Sepia/Vintage, Comic, Sketch, Halftone, Posterize.
- **Core ML style transfer (~0.3–1.0 s):** Bundled fast models (Oil, Watercolor, Charcoal, Pop Art) on Neural Engine.
- **v1 boundary:** Cloud AI styles (3D cartoon, anime, etc.) are **out of scope**; expose a stubbed `StyleProvider` protocol only — no cloud calls in v1.

### G. Silent printing & grouped session QR sharing

- **Silent AirPrint** (`UIPrintInteractionController`): Cache selected `UIPrinter` for Kodak 6×4; `print(to:)` with no confirmation sheet; configurable copy limits and 2×6 auto-cut. **`printEnabled`** per event manifest — when off, guests get QR/download only.
- **Print budget per guest session:** Configurable max **physical sheets** per `sessionId` (admin + optional manifest override). Share screen lets guests **select which saved layouts** to print; copies per action are capped separately.
- **One QR per group session:**
  - Assign each capture sequence a unique `sessionId` (UUID).
  - Upload individual shots and final composite to S3 or Cloudflare R2 at `events/{eventId}/sessions/{sessionId}/`.
  - Show one QR to `https://yourdomain.com/s/{sessionId}` — mobile gallery with Download All and per-image save/share.
- **Offline queue:** Persist manifest, edited assets, and upload state (SQLite or Core Data); retry when connectivity returns.

### H. End-of-session reviews

- **Quick feedback:** After print/QR or Done; configurable auto-reset to attract (Admin: 30–90 s).
- **Post-round idle (optional):** Admin may set idle timeouts on **Nice shots!** and **Download / print** (0–90 s, **0 = off**). When set, expiry returns to **Tap to Start** and tears down the guest session so the next guest never inherits an abandoned screen.
- **Input:** 1–5 stars (or emoji) + optional compliment tags (“Fun props!”, “Great prints!”, “Easy to use!”).
- **Optional Google Review QR:** On 5 stars, optional secondary QR for Google Reviews.
- **Storage & sync:** `eventId`, `sessionId`, timestamp, rating, tags in local SQLite; visible in admin drawer; sync when online.

### I. Hidden host / admin drawer

- **Access:** Hidden gesture (e.g. triple-tap top-left + PIN); guests cannot enter casually.
- **Controls:** Active **event** (manifest), preview of enabled modes/templates/poses, test print, toggles (auto-capture, voice, reviews), session timeouts (review/edit, feedback reset, optional idle on Nice shots! / print share), offline upload queue count, ratings summary, Anker mic/speaker status.

---

## 3. Non-functional requirements

| Category | Requirement |
| --- | --- |
| **Latency** | Still: final capture → composite preview **< 1 s**; filter switch **< 50 ms**; PNG compositing **< 200 ms**. Animated: record end → loop preview **< 3 s** at default resolution on target iPad |
| **Thermal / endurance** | Vision **off** on `idle` and **`sessionSetup`**; ~5 fps in `framing` only; **paused** during `capturing` (countdown/shutter), `reviewEdit`, `printShare`, and `feedback` for 4+ hour events |
| **Fault tolerance** | Fallback to iPad audio if Anker/hub disconnects; manual capture if face detection times out; queue-and-retry for print, upload, review sync |
| **Kiosk security** | Guided Access / Single App Mode; `UIApplication.shared.isIdleTimerDisabled = true` |

**Concurrency:** Core Image rendering, Vision inference, and S3/R2 uploads must not block the main actor (see [architecture.md](./architecture.md)).

---

## 4. Out of scope (v1)

- Cloud AI styles via external APIs (stub `StyleProvider` only)
- Wake word / wake-phrase indicator on attract (`idle`) — session voice begins only after Tap to Start

---

## 5. Booth state machine (canonical)

Guest flow uses `BoothState` — **not** a separate top-level countdown state. Countdown and shutter live under **`capturing`**; Vision and speech recognition pause there.

`idle` → **`sessionSetup`** (0–3 guest screens; auto-skip when unconfigured) → `framing` → `capturing` → (`framing` if more slots) → `reviewEdit` → **`roundComplete`** (take more photos → `sessionSetup` again, same `sessionId`) → `printShare` → `feedback` → `idle`

`sessionSetup` resolves capture mode → template → optional pose, then starts the camera and enters `framing`. Cancel from setup or framing returns to `idle` and tears down the session.

Full transition table, per-state Vision/mic policy, and view mapping: [architecture.md §4](./architecture.md#4-booth-state-machine).

**Phase 1** implements the enum through `reviewEdit` (manual path). **Session setup** (manifest-driven catalogs + auto-skip) is part of the core guest path and ships with Phase 1 once the event manifest exists; `printShare` / `feedback` may use stub views until Phases 3 and 5.

---

## 6. Build phases (Composer / Agent)

Run **one phase at a time**; verify on a physical iPad before the next. Module layout: [architecture.md §3](./architecture.md#3-repository-layout). Expanded deliverables: [architecture.md — Build phases](./architecture.md#build-phases).

| Phase | Goal | Primary deliverables |
| --- | --- | --- |
| **1 — Core loop & templates** | Manual capture, session setup, per-slot retake, compositing | `BoothStateMachine` (`sessionSetup` + auto-skip), event manifest loader, `CaptureSession` (`sessionId` at Start), `CameraManager` (start after setup), `TemplateCompositor` (< 200 ms), `AttractView`, `SessionSetupViews` (mode/template/pose), `LiveCaptureView` (Tap to Snap + safe frame), `EditReviewView` |
| **2 — Editor & filters** | On-device edit + style hooks | `StyleProvider` + `StyleDescriptor`, `CoreImageStyleProvider`, `CoreMLStyleProvider`, `CloudStyleProvider` stub, `ImageEditorEngine`, sliders + Auto Enhance + undo, 30–45 s edit timeout |
| **3 — Vision, kiosk & reviews** | Hands-free capture + operator tools | `VisionCaptureMonitor`, thermal throttling, `ReviewStore` (SQLite), `FeedbackView` (10–15 s auto-reset), `AdminPinView` (triple-tap + PIN) |
| **4 — Anker audio & voice** | Touch + voice parity after Start (including setup steps) | `VoiceSessionController`, `VoiceCommandParser` (per `BoothState` / setup step), listening pill on setup + active views, 250–400 ms post-TTS cooldown |
| **5 — Print & group QR** | Silent print + one QR per session | `SilentPrintManager`, `SessionUploader`, `OfflineQueueStore`, `QRCodeGenerator`, `ShareView`, `web-gallery/` |

Implementation names in code may use the types above; see the naming map in [architecture.md §7](./architecture.md#7-module-responsibilities).

---

## 7. Open decisions (document before implementation)

| Topic | Notes |
| --- | --- |
| Gallery backend | Hosting for `/s/{sessionId}`, object access (public vs presigned), CORS |
| Event manifest schema | JSON Schema for `eventId`, enabled capture modes, template catalog, pose catalog, per-mode default template refs, voice aliases |
| `eventId` provisioning | **Implemented:** bundled sample/demo via `BoothContentSeeder`; operators create/edit via Admin Event Setup wizard; active `eventId` in admin + optional “set active after save”. Manual Files copy + **Reindex** still supported. See [admin_event_wizard.md](./admin_event_wizard.md). |
| Pose scope | Event-wide vs per-template pose lists; whether pose applies per session or per slot in multi-shot layouts |
| Admin PIN | Storage, lockout, kiosk recovery |
| Privacy & retention | Guest consent, photo and rating retention policy |
| Print defaults | Default max copies and duplicate-print debounce values |
| `template_schema.json` | Layout schema in place; manifest references template bundle names; extend with safe-zone and print profiles as needed |