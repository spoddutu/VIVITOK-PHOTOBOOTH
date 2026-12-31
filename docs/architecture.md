# Custom iPad Photo Booth — Software Architecture

This document describes how the native iPad app, optional cloud storage, and gallery web page fit together. Requirements detail is in [requirements.md](./requirements.md). Cursor workspace rules in `.cursor/rules/photobooth.mdc` state non-negotiable constraints summarized below.

---

## 1. Architecture constraints

| Constraint | Implication |
| --- | --- |
| iPadOS 17+, Swift 5.9+, SwiftUI, MVVM + `@Observable` | View models own booth state; views observe via `@Observable` / `@Bindable` |
| Hardware: USB-C iPad, powered hub, Anker PowerConf S330, Kodak 6×4 AirPrint | Audio routing and silent print are first-class modules |
| Touch **and** voice at every **active** stage (after Tap to Start, including `sessionSetup`) | Single command surface: `VoiceCommandParser` + UI actions converge on the same intents |
| Voice lifecycle | Start listening on Start; duck/pause for TTS (+ 250–400 ms), shutter, print; stop on Done / timeout / admin exit |
| Main actor | UI and lightweight state only — offload CI, Vision, uploads |
| Cloud AI styles | `StyleProvider` with on-device implementations + **stub** for cloud (v1) |

---

## 2. System context

```mermaid
flowchart LR
  subgraph kiosk [Kiosk - iPad]
    App[PhotoBoothApp]
  end
  subgraph peripherals [Peripherals]
    Hub[USB-C Hub]
    Anker[Anker S330]
    Kodak[Kodak 6x4]
    Light[Ring Light]
  end
  subgraph cloud [Cloud - v1]
    R2[(S3 / R2)]
    Web[web-gallery /s/sessionId]
  end
  iPad --> Hub
  Hub --> Anker
  App -->|AirPrint Wi-Fi| Kodak
  Light -.->|independent power| App
  App -->|HTTPS upload| R2
  App -->|QR encodes URL| Web
  Web -->|fetch assets| R2
```

- **On-device:** capture, vision, edit, composite, print trigger, local queue, QR rendering.
- **Off-device:** durable photo storage and a static or edge-hosted gallery page (exact hosting TBD — see [requirements §7](./requirements.md#7-open-decisions-document-before-implementation)).

---

## 3. Repository layout

```
vivitok-photobooth/
├── PhotoBoothApp/
│   ├── App/            # @main, Guided Access helpers, idle timer
│   ├── Camera/         # AVCaptureSession, exposure/WB lock, per-slot capture, short clip record
│   ├── Media/          # Clip encode: boomerang MP4, GIF (off MainActor)
│   ├── Vision/         # Face/hand pose, stillness debounce
│   ├── Audio/          # AVAudioSession, TTS, SFSpeechRecognizer, ducking
│   ├── Editor/         # Core Image, Auto Enhance, StyleProvider (+ cloud stub)
│   ├── Templates/      # Template JSON loader, event manifest loader, PNG compositor
│   ├── Printing/       # UIPrinter cache, silent print, retry queue
│   ├── Sharing/        # session manifest, R2/S3 uploader, QR, offline queue
│   ├── Reviews/        # Ratings UI persistence, sync
│   ├── Views/          # SwiftUI screens per booth phase
│   └── Models/         # Event manifest, BoothState, CaptureSession, SessionReview
├── web-gallery/        # Mobile gallery for /s/{sessionId}
└── docs/
    ├── requirements.md
    ├── architecture.md
    ├── template_schema.json
    └── event_manifest_schema.json   # TBD — per-event catalogs & defaults
```

---

## 4. Booth state machine

Phases drive which views are shown, whether Vision runs, and whether the mic is active.

**Countdown is not a top-level state.** UI countdown and shutter belong to **`capturing`** (`BoothState.capturing`). Older plans that listed `COUNTDOWN` as a sibling of `FRAMING` should map to this enum (see [requirements.md §5](./requirements.md#5-booth-state-machine-canonical)).

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> SessionSetup: Tap Start\n(sessionId, chime, listen)
  SessionSetup --> SessionSetup: Auto-skip step\n(single/default choice)
  SessionSetup --> Framing: Setup complete\n(start camera)
  Framing --> Capturing: Stillness / Snap / voice
  Capturing --> Framing: Multi-slot incomplete
  Capturing --> ReviewEdit: Burst complete
  ReviewEdit --> Framing: Retake slot
  ReviewEdit --> RoundComplete: Looks good
  ReviewEdit --> RoundComplete: Review timeout (auto-commit)
  RoundComplete --> SessionSetup: Take more photos
  RoundComplete --> PrintShare: Download / print
  RoundComplete --> Idle: Optional idle timeout (Admin, 0 = off)
  PrintShare --> Feedback: Print / Done
  PrintShare --> Idle: Optional idle timeout (Admin, 0 = off)
  Feedback --> Idle: Feedback reset timer / Done
  SessionSetup --> Idle: Cancel
  Framing --> Idle: Cancel
  note right of Idle: Vision off;\nmic off (no wake)
  note right of SessionSetup: Vision off;\nmic on if voice enabled
  note right of Framing: Vision ~5fps;\nLISTENING_ACTIVE (phase 4+)
  note right of ReviewEdit: Vision paused
  note right of PrintShare: Vision paused;\nlisten with print guard
  note right of Feedback: Vision paused
```

| State | Vision | Speech recognition | Primary views |
| --- | --- | --- | --- |
| `idle` | Off | Off | `AttractView` |
| `sessionSetup` | Off | Active when voice enabled (Phase 4+) | `SessionSetupView` / `PoseInspirationView` (mode → template → pose gallery) |
| `framing` | ~5 fps face (+ optional hand); Phase 3+ | Active after Phase 4 | `LiveCaptureView` |
| `capturing` | Paused (countdown + shutter) | Paused | `LiveCaptureView` |
| `reviewEdit` | Paused | Active (touch primary for sliders) | `EditReviewView` |
| `roundComplete` | Paused | Active | `RoundCompleteView` |
| `printShare` | Paused | Active (debounced print commands) | `ShareView` |
| `feedback` | Paused | Active | `FeedbackView` |

**Session setup (`sessionSetup`):** A single booth state with an internal `SessionSetupStep` (`captureMode` → `template` → `pose`). **Capture mode** auto-skips when **0–1** enabled modes; **template** shows a tile picker when **1+** catalog entries exist for the chosen mode (overlay thumbnails), otherwise applies `defaultTemplateByMode` with no UI; **pose** shows a **paged inspiration gallery** when **1+** pose assets exist (browse only — no locked pose id). **`roundComplete`** lets guests take another round (same `sessionId`, new `SessionCaptureRound`) or proceed to share/print. Camera **`startSession()`** runs when leaving setup for `framing` (and stays up across rounds until Done/timeout).

**Admin:** Any state → `AdminPinView` overlay (PIN); exiting admin tears down listening if a session was abandoned.

---

## 5. MVVM layering

| Layer | Responsibility |
| --- | --- |
| **Views** (`Views/`) | SwiftUI; gestures; accessibility; no heavy I/O |
| **View models** (`@Observable`, co-located or `Models/`) | Map user/voice intents to state transitions; hold `BoothState` |
| **Services** (feature folders) | Camera, Vision, Audio, Editor, Templates, Printing, Sharing, Reviews — injected protocols for tests |
| **Models** | Event manifest types, `CaptureSession`, `SessionReview`, upload manifest types |

**Intent convergence:** Both button actions and `VoiceCommandParser` outcomes call the same methods on the active view model (e.g. `selectCaptureMode(_:)`, `selectTemplate(id:)`, `selectPose(id:)`, `retake(slot:)`, `commitPrint(copies:)`).

---

## 6. Concurrency model

Never block `MainActor` with:

| Workload | Suggested execution |
| --- | --- |
| `VNDetectFaceRectanglesRequest` / hand pose | Dedicated serial queue or `Task` on cooperative thread; throttle to ~5 fps in framing |
| Core Image render / filters / style transfer | Background `CIContext`; deliver `UIImage`/`CGImage` on main for preview |
| Composite template + PNG overlay | Background; target < 200 ms |
| S3/R2 multipart upload | `URLSession` background or async actor `UploadQueue` |
| SQLite / Core Data writes | Background context; publish counts to admin UI on main |

View models `await` service results and assign `@Observable` properties on the main actor.

---

## 7. Module responsibilities

### Implementation naming map

| Concept | Primary type(s) in code | Module |
| --- | --- | --- |
| State transitions | `BoothStateMachine` / `BoothViewModel` holding `BoothState` | `Models/`, `Views/` |
| Event catalogs | `EventManifestLoader` | `Templates/` |
| Camera pipeline | `CameraManager` | `Camera/` |
| Template composite | `TemplateCompositor` | `Templates/` |
| Face / stillness | `VisionCaptureMonitor` | `Vision/` |
| Voice + TTS | `VoiceSessionController` (facade over recognition + prompts) | `Audio/` |
| Speech ducking | `SpeechRecognitionCoordinator` | `Audio/` |
| Offline prompts | `PromptSpeaker` (`AVSpeechSynthesizer`) | `Audio/` |
| Print | `SilentPrintManager` | `Printing/` |
| Upload + QR | `SessionUploader`, `QRCodeGenerator`, `OfflineQueueStore` | `Sharing/` |
| Animated encode | `AnimatedMediaProcessor`, `ClipCaptureConfiguration` | `Media/` |
| Ratings | `ReviewStore` | `Reviews/` |

### Camera (`Camera/`)

- **`CameraManager`:** single `AVCaptureSession` front camera, mirrored preview layer or `AVCaptureVideoPreviewLayer` equivalent in SwiftUI.
- Per-slot still capture; burst sequencing for multi-frame templates.
- Lock exposure, focus, white balance before countdown (`captureDevice.lockForConfiguration()`).

### Vision (`Vision/`)

- **`VisionCaptureMonitor`:** face rectangles filtered by safe zone and minimum face height (~10–12% of frame); stillness displacement < ~2–3% frame width for 0.8–1.2 s → readiness; optional hand pose trigger.
- **Thermal policy:** off on `idle` and `sessionSetup`; ~5 fps in `framing` only; **paused** in `capturing`, `reviewEdit`, `printShare`, and `feedback` (matches [requirements.md §3](./requirements.md#3-non-functional-requirements)).

### Audio (`Audio/`)

- **`VoiceSessionController`:** configures `AVAudioSession` (`.playAndRecord`, `.defaultToSpeaker`) for Anker USB; observes route changes for iPad fallback; owns session-scoped start/teardown tied to `CaptureSession.id`.
- **`SpeechRecognitionCoordinator`:** `idle | listening | paused` with reasons (tts, shutter, print, cooldown); default **300 ms** post-TTS resume within the 250–400 ms window.
- **`PromptSpeaker`:** `AVSpeechSynthesizer` with ducking hooks.
- **`VoiceCommandParser`:** maps normalized phrases to intents per `BoothState` and, during `sessionSetup`, per visible catalog entries in `VoiceParseContext` (see [requirements.md §2.C](./requirements.md#c-session-scoped-voice--touch-parity-anker-powerconf-s330)).

### Templates (`Templates/`)

- **`EventManifestLoader`:** decode per-event manifest from bundle or admin path; expose enabled capture modes, template catalog entries, pose catalog, defaults, and voice aliases.
- **`TemplateLoader`:** load individual layout JSON ([template_schema.json](./template_schema.json)) by bundle name when the guest or resolver picks a template.
- **`TemplateCompositor`:** map slots → crop rects; optional guest stickers (above photos, below frame overlay); composite transparent overlay PNG (Core Graphics); export print-resolution bitmap in **< 200 ms**.

### Editor (`Editor/`)

- Adjustment pipeline as filter graph; undo stack of parameter tuples.
- `StyleProvider` protocol:

```swift
struct StyleDescriptor: Identifiable {
  var id: String
  var displayName: String
  var isCloud: Bool
}

protocol StyleProvider {
  func availableStyles() -> [StyleDescriptor]
  func apply(style: StyleDescriptor, to image: CIImage) async throws -> CIImage
}
```

- v1: `CoreImageStyleProvider` (Noir, Sepia/Vintage, Comic, Sketch, Halftone, Posterize; live thumbnails < 50 ms), `CoreMLStyleProvider` (bundled `.mlmodelc` transfer models), `CloudStyleProvider` stub (“Coming Soon”, no network).
- **`ImageEditorEngine`:** shared `CIContext`, non-destructive adjustment graph, undo stack, `CIImage.autoAdjustmentFilters()` for Auto Enhance.

### Printing (`Printing/`)

- Discover and retain `UIPrinter` for Kodak; admin “test print”.
- `print(to:)` without UI; enforce copy limit and cooldown; persist failed jobs to retry queue.

### Sharing (`Sharing/`)

- `sessionId` UUID at Start; manifest lists raw slots, composites, content-types.
- Object keys: `events/{eventId}/sessions/{sessionId}/{assetId}.jpg`.
- QR: URL template from config (default `https://yourdomain.com/s/{sessionId}`).
- Offline: SQLite table `pending_uploads` + retry on `NWPathMonitor` satisfied.

### Reviews (`Reviews/`)

- Local insert on feedback screen; optional sync endpoint or object-per-json in R2 (TBD).
- Admin aggregates: average stars, tag counts.

### App (`App/`)

- `isIdleTimerDisabled`, Guided Access documentation for operators.
- Dependency container wiring at launch.

---

## 8. Data model (core types)

| Type | Fields / notes |
| --- | --- |
| `EventManifest` | `eventId`, display name, gallery URL, enabled capture modes, `templates[]` (bundle name, `captureMode`, labels, aliases), `poses[]` (asset, title, TTS, aliases), per-mode `defaultTemplateBundleName` |
| `EventTemplate` | Decoded layout JSON: `templateId`, `captureMode`, canvas, slots, overlay path |
| `PoseDescriptor` | `id`, display title, bundle image path, optional spoken hint |
| `CaptureSession` | `sessionId`, `eventId`, active-round slot captures, `completedRounds[]`, `printsConsumedThisSession`, startedAt |
| `SessionCaptureRound` | One finished layout: template id, mode, slot images, editor snapshots, sticker placements, composite |
| `BoothState` | Enum: `idle`, `sessionSetup`, `framing`, `capturing`, `reviewEdit`, `roundComplete`, `printShare`, `feedback`; setup carries `SessionSetupStep`; capturing carries `CaptureSubphase` |
| `SessionReview` | `sessionId`, `rating`, `tags[]`, `createdAt`, `synced` flag |
| `UploadManifest` | Ordered list of keys, checksums, states: pending \| uploading \| done \| failed |

Legacy `EventConfig` in code may map 1:1 to a minimal manifest until the manifest loader ships; new work should prefer `EventManifest`.

### Session setup resolution (reference)

```text
tapStart():
  create CaptureSession + start voice (if enabled)
  state = sessionSetup
  for step in [captureMode, template, pose]:
    choices = manifest.choices(for: step, prior selections)
    if step == template && choices.count >= 1 → show SessionSetupView(template); wait for intent
    else if choices.count >= 2 → show SessionSetupView(step); wait for intent
    else if choices.count == 1 → apply choices[0]
    else if step == template → apply manifest.defaultTemplate(for: captureMode)
    else if step == pose → no pose
  await camera.startSession()
  state = framing
```

---

## 9. Voice command flow

```mermaid
sequenceDiagram
  participant G as Guest
  participant UI as BoothRootView
  participant VM as BoothViewModel
  participant AU as VoiceSessionController
  participant VP as VoiceCommandParser
  G->>UI: Tap Start
  UI->>VM: tapStart()
  VM->>AU: startListening(sessionId)
  opt sessionSetup visible
    G->>UI: touch or speech picks mode/template/pose
    UI->>VM: select* / advanceSetup()
  end
  VM->>VM: camera.startSession()
  VM->>UI: framing / LiveCaptureView
  G->>AU: speech
  AU->>VP: partial/final text
  VP->>VM: Intent.snap
  VM->>AU: pause(shutter)
  VM->>UI: triggerCapture()
  Note over AU: Resume after shutter + cooldown
```

Touch overrides: if a drag/slider is active, voice intents for conflicting actions are ignored.

---

## 10. Web gallery (`web-gallery/`)

Minimal static SPA or serverless page:

- Route: `/s/:sessionId`
- Loads manifest (public JSON index or API — **open decision**)
- UI: hero composite, grid of singles, Download All (zip or multi-save)
- No account login for guests in v1

Contract should match keys written by `Sharing/` uploader.

---

## 11. External interfaces

| Interface | Contract |
| --- | --- |
| Object storage | PUT assets under `events/{eventId}/sessions/{sessionId}/`; credentials via secure config (not in repo) |
| Gallery URL | `GET https://{host}/s/{sessionId}` |
| Event manifest + templates | `Documents/BoothContent/` (Files → On My iPad → VIVITOK Booth); manifest per `events/{eventId}/manifest.json`; layouts/overlays/poses/stickers resolve event subfolders first, then shared pools |
| AirPrint | Kodak 6×4, 300 DPI composited JPEG/PNG |

---

## 12. Security & kiosk

- Admin PIN: store salted hash in Keychain; rate-limit attempts (implementation TBD).
- No guest-facing settings.
- Guided Access prevents app exit; document MDM vs manual setup for operators.

---

## Build phases

Aligned with [requirements.md §6](./requirements.md#6-build-phases-composer--agent). Verify each phase on device before the next.

| Phase | Goal | Deliverables | Key modules |
| --- | --- | --- | --- |
| **1** | Manual capture → composite preview | `BoothStateMachine` incl. `sessionSetup` + auto-skip, `EventManifestLoader`, `CaptureSession` (`sessionId` at Start), `CameraManager` (after setup), `TemplateCompositor`, `AttractView`, `SessionSetupView`, `LiveCaptureView`, `EditReviewView` (per-slot retake). Stub or minimal `ShareView`/`FeedbackView` until Phases 3/5. | `App`, `Camera`, `Templates`, `Models`, `Views` |
| **2** | Editor + filters | `StyleProvider`, `CoreImageStyleProvider`, `CoreMLStyleProvider`, `CloudStyleProvider` stub, `ImageEditorEngine`, filter pills, sliders, Auto Enhance, undo, 30–45 s timeout | `Editor` |
| **3** | Auto-capture + kiosk + reviews | `VisionCaptureMonitor`, thermal policy, `FeedbackView` (10–15 s auto-reset), `ReviewStore` (SQLite), `AdminPinView` | `Vision`, `Reviews`, `Views` |
| **4** | Session-scoped voice | `VoiceSessionController`, `VoiceCommandParser` (setup + capture + edit + share), listening pill on setup and active views; touch wins on conflict | `Audio` |
| **5** | Print + group QR | `SilentPrintManager`, `OfflineQueueStore`, `SessionUploader`, `QRCodeGenerator`, full `ShareView`, `web-gallery/` | `Printing`, `Sharing`, `web-gallery/` |

**Suggested dependency order:** Templates and Camera before Editor; Vision after manual capture works; Audio/Voice after state machine stable; Sharing/Print last (need composite output).

### Composer prompts (reference)

Copy into Agent mode one phase at a time; prompts assume `docs/requirements.md` and this file are present.

1. *Phase 1:* Scaffold SwiftUI shell: `BoothState` through `reviewEdit` including `sessionSetup` with manifest-driven auto-skip, `CaptureSession` with UUID at Start, `CameraManager` after setup (mirrored front camera, lock exposure/WB/focus before capture), `TemplateCompositor` from `template_schema.json`, `AttractView`, `SessionSetupView` (mode/template/pose), `LiveCaptureView` (Tap to Snap, safe frame), `EditReviewView` (tap slot to retake).
2. *Phase 2:* Under `Editor/`, implement `StyleProvider`, Core Image + Core ML providers, cloud stub, `ImageEditorEngine`, wire editor UI into `EditReviewView`.
3. *Phase 3:* `VisionCaptureMonitor`, ~5 fps in `framing` only, pause elsewhere; `FeedbackView` + `ReviewStore`; triple-tap PIN `AdminPinView`.
4. *Phase 4:* Under `Audio/`, `VoiceSessionController`, session-scoped `SFSpeechRecognizer`, duck during TTS/shutter/print, `VoiceCommandParser` per state and setup catalog, listening pill on setup and capture views.
5. *Phase 5:* `SilentPrintManager`, SQLite offline queue, S3/R2 `SessionUploader`, QR to `/s/{sessionId}`, `web-gallery/` mobile page.

---

## 13. Testing hooks (recommended)

| Area | Approach |
| --- | --- |
| State machine | Unit tests on view model transitions without camera |
| Voice parser | Table-driven tests on normalized phrases |
| Template compositor | Golden image tests for fixed JSON + fixtures |
| Upload queue | In-memory `StyleProvider` / fake URL protocol |

Formal acceptance criteria remain in [requirements.md §3](./requirements.md#3-non-functional-requirements).