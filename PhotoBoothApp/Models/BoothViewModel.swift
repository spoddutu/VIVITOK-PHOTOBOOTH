import Foundation
import Observation
import UIKit

private enum RoundCommitSource {
    case looksGood
    case reviewTimeout
}

/// Booth state machine and session orchestration (MVVM).
@Observable
@MainActor
final class BoothViewModel {
    private(set) var state: BoothState = .idle {
        didSet {
            guard oldValue != state else { return }
            syncVisionWithState()
            syncVoiceWithState()
            syncPostRoundIdleTimers(from: oldValue, to: state)
            deliverVoicePromptForStateTransition(from: oldValue, to: state)
        }
    }
    private(set) var activeManifest: EventManifest
    private(set) var manifestDiagnostics: [String] = []
    private(set) var setupChoices: [SessionSetupChoice] = []
    private(set) var poseInspirationPoses: [PoseDescriptor] = []
    private(set) var poseGalleryPageIndex = 0
    private(set) var selectedPrintRoundIds: Set<UUID> = []
    private(set) var canSetupGoBack = false
    private(set) var template: EventTemplate?
    private(set) var captureSession: CaptureSession?
    private(set) var currentSlotIndex: Int = 0
    private(set) var compositePreview: UIImage?
    private(set) var retakeSlotId: String?
    private(set) var lastErrorMessage: String?

    // MARK: - Editor (Phase 2)

    private(set) var reviewPhase: EditReviewPhase = .composite
    private(set) var selectedReviewSlotId: String?
    /// Committed per-slot edits applied when compositing.
    private(set) var slotEditorSnapshots: [String: EditorSnapshot] = [:]
    /// Working snapshot while `reviewPhase` is `.editingSlot`.
    private(set) var editorSnapshot: EditorSnapshot = .initial
    private(set) var slotEditPreview: UIImage?
    private(set) var isRebuildingSlotPreview = false
    private(set) var availableStyles: [StyleDescriptor] = []
    private(set) var reviewSecondsRemaining: Int?
    private(set) var feedbackSecondsRemaining: Int?
    private(set) var roundCompleteSecondsRemaining: Int?
    private(set) var printShareSecondsRemaining: Int?
    /// Set when review auto-commit runs; clears on next idle or manual Looks Good.
    private(set) var roundCompleteFromReviewTimeout = false
    private(set) var sessionNotice: String?
    private(set) var isRebuildingComposite = false
    private(set) var reviewSummary = ReviewSummary(reviewCount: 0, averageRating: 0, tagCounts: [:])

    /// Loop preview file for the active animated round (before Looks Good).
    private(set) var animatedPreviewURL: URL?
    private var pendingAnimatedResult: AnimatedCaptureResult?

    // MARK: - Full-composite stickers

    private(set) var roundStickerPlacements: [StickerPlacement] = []
    private(set) var isStickerDecorating = false
    private(set) var selectedStickerInstanceId: UUID?

    // MARK: - Print & share (Phase 5)

    var printCopies = 1
    private(set) var shareStatusMessage: String?
    private(set) var pendingUploadCount = 0
    let silentPrintManager = SilentPrintManager()

    var autoCaptureEnabled = KioskSettings.autoCaptureEnabled {
        didSet {
            KioskSettings.autoCaptureEnabled = autoCaptureEnabled
            syncVisionConfiguration()
        }
    }

    var handPoseTriggerEnabled = KioskSettings.handPoseTriggerEnabled {
        didSet {
            KioskSettings.handPoseTriggerEnabled = handPoseTriggerEnabled
            syncVisionConfiguration()
        }
    }

    var voiceCommandsEnabled = KioskSettings.voiceCommandsEnabled {
        didSet {
            KioskSettings.voiceCommandsEnabled = voiceCommandsEnabled
            voiceSession.setDisabled(!voiceCommandsEnabled)
            syncVoiceWithState()
        }
    }

    var postCaptureEditEnabled = KioskSettings.postCaptureEditEnabled {
        didSet {
            KioskSettings.bindPostCaptureEditEnabled(postCaptureEditEnabled)
            applyPostCaptureEditDisabledEffects()
        }
    }

    var reviewEditTimeoutEnabled = KioskSettings.reviewEditTimeoutEnabled {
        didSet { KioskSettings.bindReviewEditTimeoutEnabled(reviewEditTimeoutEnabled) }
    }

    private var effectiveReviewEditTimeoutEnabled: Bool {
        postCaptureEditEnabled && reviewEditTimeoutEnabled
    }

    var reviewEditTimeoutSeconds = KioskSettings.reviewEditTimeoutSeconds {
        didSet { KioskSettings.bindReviewEditTimeoutSeconds(reviewEditTimeoutSeconds) }
    }

    var feedbackAutoResetSeconds = KioskSettings.feedbackAutoResetSeconds {
        didSet { KioskSettings.bindFeedbackAutoResetSeconds(feedbackAutoResetSeconds) }
    }

    var roundCompleteIdleTimeoutSeconds = KioskSettings.roundCompleteIdleTimeoutSeconds {
        didSet { KioskSettings.bindRoundCompleteIdleTimeoutSeconds(roundCompleteIdleTimeoutSeconds) }
    }

    var printShareIdleTimeoutSeconds = KioskSettings.printShareIdleTimeoutSeconds {
        didSet { KioskSettings.bindPrintShareIdleTimeoutSeconds(printShareIdleTimeoutSeconds) }
    }

    /// Touch wins over voice while a slider is actively dragged (requirements §2.C).
    var isEditorSliderDragging = false

    /// Shared with `FeedbackView` so voice star/tags stay in sync with touch.
    var voiceFeedbackRating = 0
    var voiceFeedbackTags: Set<String> = []

    var canUndoEditor: Bool { !editorUndoStack.isEmpty }
    var canUndoStickers: Bool { !stickerUndoStack.isEmpty }

    var stickersFeatureEnabled: Bool {
        !manifestLoader.availableStickers(manifest: activeManifest).isEmpty
    }

    var availableStickers: [StickerDescriptor] {
        manifestLoader.availableStickers(manifest: activeManifest)
    }

    var effectiveMaxStickersPerRound: Int {
        max(1, activeManifest.maxStickersPerRound ?? EventManifest.defaultMaxStickersPerRound)
    }

    var canAddMoreStickers: Bool {
        roundStickerPlacements.count < effectiveMaxStickersPerRound
    }
    var showsReviewTimeoutWarning: Bool {
        guard let reviewSecondsRemaining else { return false }
        return reviewSecondsRemaining <= KioskSettings.reviewEditWarningThresholdSeconds
    }

    let camera = CameraManager()
    let voiceSession = VoiceSessionController()
    let reviewStore = ReviewStore()
    private let templateLoader = TemplateLoader()
    private let manifestLoader = EventManifestLoader()
    private let poseAssetLoader = PoseAssetLoader()
    private let stickerAssetLoader = StickerAssetLoader()
    private let compositor = TemplateCompositor()
    private let editor = ImageEditorEngine()
    private let visionMonitor = VisionCaptureMonitor()
    private let offlineQueueStore = OfflineQueueStore()
    private let sessionUploader: SessionUploader

    private var editorUndoStack: [EditorSnapshot] = []
    private var stickerUndoStack: [[StickerPlacement]] = []
    private var slotPreviewRebuildTask: Task<Void, Never>?
    private var countdownTask: Task<Void, Never>?
    private var reviewTimerTask: Task<Void, Never>?
    private var feedbackTimerTask: Task<Void, Never>?
    private var roundCompleteIdleTimerTask: Task<Void, Never>?
    private var printShareIdleTimerTask: Task<Void, Never>?
    private var sessionNoticeTask: Task<Void, Never>?
    private var pendingRoundCommitSource: RoundCommitSource?
    private var compositeRebuildTask: Task<Void, Never>?
    private var voicePrintTask: Task<Void, Never>?
    private var shareEnqueueTask: Task<Void, Never>?
    private var lastVoicePrintAt: Date?
    private var lastVoiceHandledKey: String?
    private var lastVoiceHandledAt: Date?
    private var setupContext = SessionSetupContext()
    private var setupStepsShown: [SessionSetupStep] = []
    private var templateLayoutURL: URL?
    private var cameraSessionStarted = false
    private static let countdownSeconds = 3
    private static let voicePrintDebounceSeconds: TimeInterval = 2

    var eventConfig: EventConfig { EventConfig.from(manifest: activeManifest) }

    /// Rental / operator contact on the attract screen (`rentalContactInfo` or kiosk default).
    var attractRentalContactInfo: String {
        let custom = activeManifest.rentalContactInfo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? KioskSettings.defaultRentalContactInfo : custom
    }
    var contentLibraryPath: String { BoothContentPaths.contentRoot.path }
    var filesAppContentHint: String { BoothContentPaths.filesAppBoothContentHint }

    private(set) var contentLibraryScanGeneration = 0

    var availableEventIds: [String] {
        _ = contentLibraryScanGeneration
        return BoothContentPaths.listEventIds()
    }

    init(manifest: EventManifest? = nil) {
        BoothContentSeeder.seedIfNeeded()
        let loaded = manifest ?? (try? manifestLoader.load(eventId: KioskSettings.activeEventId))
        self.activeManifest = loaded ?? Self.fallbackManifest()
        self.sessionUploader = SessionUploader(store: offlineQueueStore)
        refreshManifestDiagnostics()
        configureVisionMonitor()
        configureVoiceSession()
        configureSessionUploader()
        syncVisionWithState()
        syncVoiceWithState()
        Task { await loadEditorStyles() }
        if let url = URL(string: KioskSettings.kodakPrinterURLString),
           !KioskSettings.kodakPrinterURLString.isEmpty {
            silentPrintManager.discoverPrinter(at: url)
        }
    }

    private func configureSessionUploader() {
        Task { [weak self] in
            guard let self else { return }
            await self.sessionUploader.setPendingCountHandler { count in
                Task { @MainActor in
                    self.pendingUploadCount = count
                }
            }
            await self.sessionUploader.start()
            let count = await self.offlineQueueStore.pendingCount()
            await MainActor.run { self.pendingUploadCount = count }
        }
    }

    var galleryURLForSession: String? {
        guard let sessionId = captureSession?.sessionId else { return nil }
        return SessionSharePaths.galleryURL(base: eventConfig.galleryBaseURL, sessionId: sessionId)
    }

    var effectiveMaxPrintsPerSession: Int {
        max(0, activeManifest.maxPrintsPerSession ?? KioskSettings.maxPrintsPerSession)
    }

    var printsRemainingThisSession: Int {
        guard let session = captureSession else { return effectiveMaxPrintsPerSession }
        return max(0, effectiveMaxPrintsPerSession - session.printsConsumedThisSession)
    }

    var completedRoundCount: Int {
        captureSession?.completedRounds.count ?? 0
    }

    var lastCompletedRoundPreview: UIImage? {
        captureSession?.completedRounds.last?.posterPreview
    }

    var hasPrintableCompletedRounds: Bool {
        captureSession?.completedRounds.contains(where: \.isPrintable) ?? false
    }

    var shareShowsPrintColumn: Bool {
        activeManifest.printEnabled && hasPrintableCompletedRounds
    }

    var shareRoundItems: [ShareRoundItem] {
        guard let rounds = captureSession?.completedRounds else { return [] }
        return rounds.enumerated().compactMap { index, round in
            guard round.isPrintable, let preview = round.posterPreview else { return nil }
            return ShareRoundItem(
                id: round.id,
                label: round.displayLabel.isEmpty ? "Layout \(index + 1)" : round.displayLabel,
                preview: preview,
                isSelected: selectedPrintRoundIds.contains(round.id)
            )
        }
    }

    func requestPrint() {
        guard state == .printShare, activeManifest.printEnabled else { return }
        let copies = printCopies
        voicePrintTask?.cancel()
        voicePrintTask = Task { [weak self] in
            await self?.performPrintSelected(copiesEach: copies)
        }
    }

    func togglePrintRoundSelection(_ roundId: UUID) {
        guard state == .printShare else { return }
        if selectedPrintRoundIds.contains(roundId) {
            selectedPrintRoundIds.remove(roundId)
        } else {
            selectedPrintRoundIds.insert(roundId)
        }
    }

    func adminTestPrint() {
        Task { [weak self] in
            guard let self else { return }
            let image = self.lastCompletedRoundPreview
                ?? self.compositePreview
                ?? Self.placeholderTestPrintImage()
            await self.silentPrintManager.adminTestPrint(image: image)
        }
    }

    func bindPrinterURLString(_ urlString: String) {
        KioskSettings.kodakPrinterURLString = urlString
        guard let url = URL(string: urlString), !urlString.isEmpty else { return }
        silentPrintManager.discoverPrinter(at: url)
    }

    func refreshPendingUploadCount() async {
        pendingUploadCount = await offlineQueueStore.pendingCount()
    }

    private func performPrintSelected(copiesEach: Int) async {
        guard var session = captureSession else { return }
        let selected = session.completedRounds.filter { selectedPrintRoundIds.contains($0.id) }
        guard !selected.isEmpty else {
            lastErrorMessage = "Select at least one layout to print."
            return
        }
        let sheetsNeeded = selected.count * copiesEach
        if sheetsNeeded > printsRemainingThisSession {
            lastErrorMessage = "Not enough prints left this visit. Select fewer layouts or copies."
            return
        }

        voiceSession.pauseForPrint()
        for round in selected {
            guard let image = round.layoutComposite else { continue }
            await silentPrintManager.print(image: image, copies: copiesEach)
        }
        await silentPrintManager.processRetryQueue()
        session.recordPrintsIssued(sheetsNeeded)
        captureSession = session
        voiceSession.resumeAfterPrint()
    }

    private static func placeholderTestPrintImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 600))
        return renderer.image { ctx in
            UIColor.systemIndigo.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 400, height: 600))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 28),
                .foregroundColor: UIColor.white,
            ]
            "Test Print".draw(at: CGPoint(x: 90, y: 280), withAttributes: attrs)
        }
    }

    private func configureVoiceSession() {
        voiceSession.onRecognizedText = { [weak self] text, isFinal in
            Task { @MainActor in
                self?.handleVoiceUtterance(text, isFinal: isFinal)
            }
        }
    }

    private func syncVoiceWithState() {
        voiceSession.sync(boothState: state, voiceEnabled: voiceCommandsEnabled)
    }

    private func deliverVoicePromptForStateTransition(from old: BoothState, to new: BoothState) {
        guard voiceCommandsEnabled else { return }
        switch new {
        case .roundComplete where old != .roundComplete:
            switch pendingRoundCommitSource {
            case .reviewTimeout:
                voiceSession.speakGuestHint("Time's up — your photos are ready")
            case .looksGood, nil:
                voiceSession.speakGuestHint("Do you want to try more photos?")
            }
            pendingRoundCommitSource = nil
        case .feedback where old != .feedback:
            voiceSession.speakGuestHint("Thank you! Leave a rating on the screen.")
        default:
            break
        }
    }

    private func voiceParseContext() -> VoiceParseContext {
        var base = VoiceParseContext.from(template: template, styles: availableStyles)
        if state == .reviewEdit, case .editingSlot = reviewPhase {
            base.isEditingSlot = true
        }
        if state == .reviewEdit, case .animatedPreview = reviewPhase {
            base.isAnimatedRoundReview = true
        }
        if case .sessionSetup(let step) = state {
            base.setupStep = step
            base.setupChoiceLabels = setupChoices.map(\.displayTitle)
            base.setupAliases = voiceAliasesForSetupChoices(setupChoices)
        }
        return base
    }

    private func voiceAliasesForSetupChoices(_ choices: [SessionSetupChoice]) -> [String: String] {
        var map: [String: String] = [:]
        for (index, choice) in choices.enumerated() {
            let key = choice.id
            map[VoiceParseContext.normalize(choice.displayTitle)] = key
            switch choice {
            case .captureMode(let mode):
                map[VoiceParseContext.normalize(mode.guestDisplayName)] = key
                map[VoiceParseContext.normalize(mode.rawValue)] = key
                if mode == .boomerang {
                    map[VoiceParseContext.normalize("boomerang")] = key
                }
                if mode == .gifLoop {
                    map[VoiceParseContext.normalize("gif")] = key
                    map[VoiceParseContext.normalize("gif loop")] = key
                }
            case .template(let entry):
                for alias in entry.voiceAliases {
                    map[VoiceParseContext.normalize(alias)] = key
                }
            case .pose(let pose):
                for alias in pose.voiceAliases {
                    map[VoiceParseContext.normalize(alias)] = key
                }
            }
            map[VoiceParseContext.normalize("option \(index + 1)")] = key
            map[VoiceParseContext.normalize("number \(index + 1)")] = key
        }
        return map
    }

    private func handleVoiceUtterance(_ text: String, isFinal: Bool) {
        guard voiceCommandsEnabled else { return }
        let parseContext = voiceParseContext()
        let intent = voiceSession.parse(text: text, state: state, context: parseContext)
        guard intent != .none else { return }
        if !isFinal, !voiceIntentAllowedFromPartial(intent, text: text, context: parseContext) { return }

        let phraseKey = VoiceParseContext.normalize(text) + "|" + String(describing: intent)
        let now = Date()
        if phraseKey == lastVoiceHandledKey,
           let last = lastVoiceHandledAt,
           now.timeIntervalSince(last) < 1.2 {
            return
        }
        lastVoiceHandledKey = phraseKey
        lastVoiceHandledAt = now

        if state == .reviewEdit, isEditorSliderDragging {
            switch intent {
            case .selectStyle, .autoEnhance, .undo:
                return
            default:
                break
            }
        }

        if state == .reviewEdit, !postCaptureEditEnabled {
            switch intent {
            case .beginEdit, .commitSlotEdit, .cancelSlotEdit, .selectStyle, .autoEnhance, .undo:
                return
            default:
                break
            }
        }

        if state == .reviewEdit, case .editingSlot = reviewPhase {
            switch intent {
            case .looksGood, .beginEdit, .retake:
                return
            default:
                break
            }
        } else if state == .reviewEdit, case .animatedPreview = reviewPhase {
            switch intent {
            case .commitSlotEdit, .cancelSlotEdit, .beginEdit, .selectStyle, .autoEnhance, .undo:
                return
            default:
                break
            }
        } else if state == .reviewEdit {
            switch intent {
            case .commitSlotEdit, .cancelSlotEdit, .selectStyle, .autoEnhance, .undo:
                return
            default:
                break
            }
        }

        switch intent {
        case .selectSetupChoice(let choiceId):
            guard let choice = setupChoices.first(where: { $0.id == choiceId }) else { return }
            selectSetupChoice(choice)
        case .setupBack:
            guard case .sessionSetup = state else { return }
            setupBack()
        case .snap:
            tapSnap()
        case .cancel:
            guard !state.isCaptureRoundLocked else { return }
            Task { await cancelToIdle() }
        case .retake(let slotNumber):
            retakeFromVoice(slotNumber: slotNumber)
        case .looksGood:
            looksGood()
        case .beginEdit:
            beginEditingSelectedSlot()
        case .commitSlotEdit:
            commitSlotEdit()
        case .cancelSlotEdit:
            cancelSlotEdit()
        case .selectStyle(let id):
            selectStyle(id: id)
        case .autoEnhance:
            autoEnhance()
        case .undo:
            undoEditor()
        case .printCopies(let copies):
            voiceRequestPrint(copies: copies)
        case .continuePoseGallery:
            continueFromPoseGallery()
        case .poseGalleryNext:
            advancePoseGalleryPage(delta: 1)
        case .poseGalleryPrevious:
            advancePoseGalleryPage(delta: -1)
        case .takeMorePhotos:
            takeMorePhotos()
        case .finishSharing:
            proceedToPrintShare()
        case .finishSession:
            voiceFinishCurrentStage()
        case .setRating(let rating):
            voiceFeedbackRating = rating
        case .addTag(let tag):
            voiceFeedbackTags.insert(tag)
        case .none:
            break
        }
    }

    private func voiceIntentAllowedFromPartial(_ intent: VoiceIntent, text: String, context: VoiceParseContext) -> Bool {
        switch intent {
        case .selectSetupChoice:
            let phrase = VoiceParseContext.normalize(text)
            return context.setupAliases[phrase] != nil
        case .selectStyle, .setRating, .addTag, .retake, .none:
            return false
        default:
            return true
        }
    }

    private func retakeFromVoice(slotNumber: Int) {
        if case .animatedPreview = reviewPhase {
            retakeAnimatedClip()
            return
        }
        guard let template else { return }
        let index = slotNumber - 1
        guard index >= 0, index < template.orderedSlotIds.count else { return }
        retake(slotId: template.orderedSlotIds[index])
    }

    private func voiceRequestPrint(copies: Int) {
        guard state == .printShare else { return }
        let now = Date()
        if let last = lastVoicePrintAt, now.timeIntervalSince(last) < Self.voicePrintDebounceSeconds {
            return
        }
        lastVoicePrintAt = now
        voicePrintTask?.cancel()
        voicePrintTask = Task { [weak self] in
            await self?.performPrintSelected(copiesEach: copies)
        }
    }

    private func voiceFinishCurrentStage() {
        switch state {
        case .printShare:
            donePrintShare()
        case .feedback:
            guard voiceFeedbackRating > 0 else { return }
            submitFeedback(rating: voiceFeedbackRating, tags: Array(voiceFeedbackTags))
            Task { await finishFeedback() }
        default:
            break
        }
    }

    private func configureVisionMonitor() {
        syncVisionConfiguration()
        visionMonitor.onReadyForCapture = { [weak self] in
            Task { @MainActor in
                self?.handleVisionReady()
            }
        }
        camera.onVideoSampleBuffer = { [visionMonitor] buffer in
            visionMonitor.enqueue(sampleBuffer: buffer)
        }
    }

    private func syncVisionConfiguration() {
        var config = VisionCaptureMonitor.Configuration()
        config.handPoseTriggerEnabled = KioskSettings.handPoseTriggerEnabled
        visionMonitor.updateConfiguration(config)
    }

    private func syncVisionWithState() {
        switch state {
        case .idle, .sessionSetup:
            visionMonitor.setMode(.off)
        case .framing:
            visionMonitor.setMode(.framing)
        case .capturing, .reviewEdit, .roundComplete, .printShare, .feedback:
            visionMonitor.setMode(.paused)
        }
    }

    private func handleVisionReady() {
        guard state == .framing, autoCaptureEnabled else { return }
        beginCaptureSequence()
    }

    func reloadActiveEventFromSettings() {
        guard state == .idle else { return }
        if let manifest = try? manifestLoader.load(eventId: KioskSettings.activeEventId) {
            activeManifest = manifest
            refreshManifestDiagnostics()
        }
    }

    /// Rescan `Documents/BoothContent` after operators copy files via the Files app (idle only).
    func reloadContentLibraryFromDisk() {
        guard state == .idle else { return }
        BoothContentPaths.prepareLibraryAtLaunch()
        contentLibraryScanGeneration += 1
        let ids = BoothContentPaths.listEventIds()
        if !ids.contains(KioskSettings.activeEventId), let fallback = ids.first {
            KioskSettings.activeEventId = fallback
        }
        reloadActiveEventFromSettings()
    }

    func reindexActiveEventFromDisk() async {
        guard state == .idle else { return }
        let eventId = KioskSettings.activeEventId
        let preserving = try? EventManifestLoader().load(eventId: eventId)
        do {
            let result = try await Task.detached {
                try BoothContentIndexer().reindex(eventId: eventId, preserving: preserving)
            }.value
            try await Task.detached {
                try EventManifestWriter().write(result.manifest, eventId: eventId)
            }.value
            await MainActor.run {
                reloadContentLibraryFromDisk()
            }
        } catch {
            await MainActor.run {
                lastErrorMessage = error.localizedDescription
            }
        }
    }

    func setActiveEvent(id: String) {
        guard state == .idle else { return }
        KioskSettings.activeEventId = id
        reloadActiveEventFromSettings()
    }

    func refreshManifestDiagnostics() {
        let validation = manifestLoader.validate(activeManifest)
        manifestDiagnostics = validation.warnings
    }

    func manifestPreviewLines() -> [String] {
        var lines: [String] = []
        lines.append("Modes: \(activeManifest.enabledCaptureModes.map(\.guestDisplayName).joined(separator: ", "))")
        for mode in activeManifest.enabledCaptureModes {
            let entries = activeManifest.templates.filter { $0.captureMode == mode }
            if entries.isEmpty {
                lines.append("  \(mode.guestDisplayName): (default only)")
            } else {
                let names = entries.map(\.displayName).joined(separator: ", ")
                lines.append("  \(mode.guestDisplayName): \(names)")
            }
        }
        lines.append("Poses: \(activeManifest.poses.count)")
        let stickerCount = manifestLoader.availableStickers(manifest: activeManifest).count
        lines.append(
            "Stickers: \(activeManifest.stickersEnabled ? "\(stickerCount) configured" : "disabled")"
        )
        lines.append("Print: \(activeManifest.printEnabled ? "enabled" : "QR only")")
        lines.append("Max prints/session: \(activeManifest.maxPrintsPerSession ?? KioskSettings.maxPrintsPerSession)")
        return lines
    }

    func poseThumbnail(for pose: PoseDescriptor) -> UIImage? {
        poseAssetLoader.imageIfPresent(for: pose, eventId: activeManifest.eventId)
    }

    func stickerThumbnail(for sticker: StickerDescriptor) -> UIImage? {
        stickerAssetLoader.imageIfPresent(for: sticker, eventId: activeManifest.eventId)
    }

    func templateThumbnail(for entry: TemplateCatalogEntry) -> UIImage? {
        guard let layoutURL = BoothContentPaths.layoutFileURL(
            fileName: entry.layoutFileName,
            eventId: activeManifest.eventId
        ) else { return nil }
        guard let loaded = try? templateLoader.loadTemplate(from: layoutURL) else { return nil }
        return try? templateLoader.overlayImage(
            named: loaded.overlay.assetPath,
            templatesDirectory: layoutURL.deletingLastPathComponent(),
            eventId: activeManifest.eventId
        )
    }

    private static func fallbackManifest() -> EventManifest {
        EventManifest(
            eventId: EventConfig.sample.eventId,
            displayName: EventConfig.sample.displayName,
            galleryBaseURL: EventConfig.sample.galleryBaseURL,
            googleReviewURL: EventConfig.sample.googleReviewURL,
            enabledCaptureModes: [.grid4x6],
            templates: [
                TemplateCatalogEntry(
                    id: "grid_4x6-sample",
                    layoutFileName: "grid_4x6_sample.json",
                    captureMode: .grid4x6,
                    displayName: "4-Photo Grid"
                ),
            ],
            defaultTemplateByMode: ["grid_4x6": "grid_4x6-sample"]
        )
    }

    func clearError() {
        lastErrorMessage = nil
    }

    func showSessionNotice(_ text: String) {
        sessionNotice = text
        sessionNoticeTask?.cancel()
        sessionNoticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.sessionNotice = nil
        }
    }

    private func loadEditorStyles() async {
        let styles = await editor.allStyles()
        availableStyles = styles
    }

    // MARK: - Intents

    func tapStart() async {
        guard state == .idle else { return }
        refreshManifestDiagnostics()
        let validation = manifestLoader.validate(activeManifest)
        guard validation.isRunnable else {
            lastErrorMessage = validation.warnings.first ?? "Event manifest is not ready."
            return
        }
        lastErrorMessage = nil
        retakeSlotId = nil
        compositePreview = nil
        template = nil
        templateLayoutURL = nil
        poseInspirationPoses = []
        poseGalleryPageIndex = 0
        selectedPrintRoundIds = []
        resetEditorState()
        setupContext = SessionSetupContext()
        setupStepsShown = []
        setupChoices = []
        canSetupGoBack = false
        cameraSessionStarted = false

        captureSession = CaptureSession(eventId: activeManifest.eventId)
        currentSlotIndex = 0
        voiceFeedbackRating = 0
        voiceFeedbackTags = []

        if let sessionId = captureSession?.sessionId {
            await voiceSession.startSession(sessionId: sessionId, voiceEnabled: voiceCommandsEnabled)
        }
        if voiceCommandsEnabled {
            let title = activeManifest.displayName
            voiceSession.speakGuestHint(
                "Thanks for coming to \(title). Explore the photobooth to capture the memories."
            )
        }
        await advanceSessionSetup(from: .captureMode)
    }

    func selectSetupChoice(_ choice: SessionSetupChoice) {
        guard case .sessionSetup = state else { return }
        applySetupChoice(choice)
        Task { await advanceSessionSetup(afterUserSelection: true) }
    }

    func setupBack() {
        guard case .sessionSetup = state, setupStepsShown.count > 1 else { return }
        _ = setupStepsShown.popLast()
        guard let target = setupStepsShown.last else { return }
        rewindSetupContext(to: target)
        canSetupGoBack = setupStepsShown.count > 1
        Task { await presentSetupStep(target) }
    }

    private func applySetupChoice(_ choice: SessionSetupChoice) {
        switch choice {
        case .captureMode(let mode):
            setupContext.selectedCaptureMode = mode
        case .template(let entry):
            setupContext.selectedTemplateCatalogId = entry.id
        case .pose:
            break
        }
    }

    private func rewindSetupContext(to step: SessionSetupStep) {
        switch step {
        case .captureMode:
            setupContext = SessionSetupContext()
        case .template:
            setupContext.selectedTemplateCatalogId = nil
        case .pose:
            poseGalleryPageIndex = 0
        }
    }

    func setPoseGalleryPage(index: Int) {
        guard !poseInspirationPoses.isEmpty else { return }
        let clamped = min(max(index, 0), poseInspirationPoses.count - 1)
        poseGalleryPageIndex = clamped
    }

    func advancePoseGalleryPage(delta: Int) {
        setPoseGalleryPage(index: poseGalleryPageIndex + delta)
    }

    func continueFromPoseGallery() {
        guard case .sessionSetup(.pose) = state else { return }
        Task { await advanceSessionSetup(from: .pose, afterUserSelection: true) }
    }

    func speakPoseHint(_ text: String) {
        voiceSession.speakGuestHint(text)
    }

    private func advanceSessionSetup(from step: SessionSetupStep? = nil, afterUserSelection: Bool = false) async {
        let steps = SessionSetupStep.allCases
        let startIndex = step.flatMap { steps.firstIndex(of: $0) } ?? 0
        var index = afterUserSelection ? (setupStepsShown.last.flatMap { steps.firstIndex(of: $0).map { $0 + 1 } } ?? startIndex) : startIndex

        while index < steps.count {
            let currentStep = steps[index]

            if currentStep == .pose {
                let poses = manifestLoader.availablePoses(manifest: activeManifest)
                if poses.isEmpty {
                    index += 1
                    continue
                }
                poseInspirationPoses = poses
                poseGalleryPageIndex = 0
                setupChoices = poses.map { .pose($0) }
                await presentSetupStep(.pose, choices: setupChoices)
                return
            }

            let choices = manifestLoader.choices(for: currentStep, manifest: activeManifest, context: setupContext)

            if choices.isEmpty {
                if currentStep == .template {
                    if setupContext.selectedCaptureMode?.isAnimated == true {
                        index += 1
                        continue
                    }
                    guard applyDefaultTemplateSelection() else {
                        lastErrorMessage = "No template available for this mode."
                        await cancelToIdle()
                        return
                    }
                }
                index += 1
                continue
            }

            if choices.count == 1, currentStep != .template, let sole = choices.first {
                applySetupChoice(sole)
                index += 1
                continue
            }

            await presentSetupStep(currentStep, choices: choices)
            return
        }

        await completeSessionSetup()
    }

    private func presentSetupStep(_ step: SessionSetupStep, choices: [SessionSetupChoice]? = nil) async {
        let resolved = choices ?? manifestLoader.choices(
            for: step,
            manifest: activeManifest,
            context: setupContext
        )
        setupChoices = resolved
        if !setupStepsShown.contains(step) {
            setupStepsShown.append(step)
        }
        canSetupGoBack = setupStepsShown.count > 1
        state = .sessionSetup(step)
        await voiceSession.ensureListeningReady()
    }

    @discardableResult
    private func applyDefaultTemplateSelection() -> Bool {
        guard let mode = setupContext.selectedCaptureMode,
              let entry = activeManifest.defaultTemplate(for: mode) else { return false }
        setupContext.selectedTemplateCatalogId = entry.id
        return true
    }

    private func completeSessionSetup() async {
        guard var session = captureSession,
              let mode = setupContext.selectedCaptureMode
        else {
            lastErrorMessage = "Could not start this session."
            await cancelToIdle()
            return
        }

        if mode.isAnimated {
            template = nil
            templateLayoutURL = nil
            session.recordSetup(captureMode: mode, templateCatalogId: nil)
            captureSession = session
        } else {
            guard let entry = manifestLoader.resolveTemplateEntry(manifest: activeManifest, context: setupContext) else {
                lastErrorMessage = "Could not resolve template for this session."
                await cancelToIdle()
                return
            }

            guard let layoutURL = BoothContentPaths.layoutFileURL(
                fileName: entry.layoutFileName,
                eventId: activeManifest.eventId
            ) else {
                lastErrorMessage = "Template layout not found: \(entry.layoutFileName)"
                await cancelToIdle()
                return
            }
            do {
                let loaded = try templateLoader.loadTemplate(from: layoutURL)
                template = loaded
                templateLayoutURL = layoutURL.deletingLastPathComponent()
                session.recordSetup(captureMode: mode, templateCatalogId: entry.id)
                captureSession = session
            } catch {
                lastErrorMessage = error.localizedDescription
                await cancelToIdle()
                return
            }
        }

        let cameraOK = await camera.startSession()
        guard cameraOK else {
            lastErrorMessage = camera.lastStartDiagnostic ?? CameraManagerError.configurationFailed.localizedDescription
            await cancelToIdle()
            return
        }
        cameraSessionStarted = true
        state = .framing
        await voiceSession.ensureListeningReady()
    }

    func tapSnap() {
        guard state == .framing, captureSession != nil else { return }
        beginCaptureSequence()
    }

    func cancelToIdle() async {
        await endGuestSessionToIdle()
    }

    func selectReviewSlot(_ slotId: String) {
        guard state == .reviewEdit, reviewPhase == .composite, let template,
              template.slots.contains(where: { $0.id == slotId }) else { return }
        selectedReviewSlotId = slotId
    }

    func beginEditingSelectedSlot() {
        guard postCaptureEditEnabled, state == .reviewEdit, reviewPhase == .composite else { return }
        if let selectedReviewSlotId {
            beginEditing(slotId: selectedReviewSlotId)
        } else if let template, let first = template.orderedSlotIds.first {
            beginEditing(slotId: first)
        }
    }

    func beginEditing(slotId: String) {
        guard postCaptureEditEnabled, state == .reviewEdit, reviewPhase == .composite, let template,
              template.slots.contains(where: { $0.id == slotId }) else { return }
        isStickerDecorating = false
        selectedStickerInstanceId = nil
        selectedReviewSlotId = slotId
        reviewPhase = .editingSlot(slotId: slotId)
        editorSnapshot = slotEditorSnapshots[slotId] ?? .initial
        editorUndoStack.removeAll()
        slotEditPreview = nil
        Task { await rebuildSlotPreview(slotId: slotId) }
    }

    func commitSlotEdit() {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot(let slotId) = reviewPhase else { return }
        slotEditorSnapshots[slotId] = editorSnapshot
        reviewPhase = .composite
        editorUndoStack.removeAll()
        slotEditPreview = nil
        Task { await rebuildComposite() }
    }

    func cancelSlotEdit() {
        guard state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        reviewPhase = .composite
        editorSnapshot = .initial
        editorUndoStack.removeAll()
        slotEditPreview = nil
        slotPreviewRebuildTask?.cancel()
    }

    func retake(slotId: String) {
        guard state == .reviewEdit, reviewPhase == .composite, let template,
              template.slots.contains(where: { $0.id == slotId }) else { return }
        isStickerDecorating = false
        selectedStickerInstanceId = nil
        stopReviewTimer()
        retakeSlotId = slotId
        slotEditorSnapshots.removeValue(forKey: slotId)
        if let index = template.orderedSlotIds.firstIndex(of: slotId) {
            currentSlotIndex = index
        }
        compositePreview = nil
        visionMonitor.resetFramingSpell()
        state = .framing
    }

    func looksGood() {
        guard state == .reviewEdit else { return }
        switch reviewPhase {
        case .composite:
            break
        case .animatedPreview:
            break
        case .editingSlot:
            return
        }
        stopReviewTimer()
        retakeSlotId = nil
        isStickerDecorating = false
        selectedStickerInstanceId = nil
        roundCompleteFromReviewTimeout = false
        Task { await commitCurrentRoundAndPromptContinue(source: .looksGood) }
    }

    func retakeAnimatedClip() {
        guard state == .reviewEdit, case .animatedPreview = reviewPhase else { return }
        stopReviewTimer()
        clearAnimatedCaptureDraft()
        visionMonitor.resetFramingSpell()
        state = .framing
    }

    private func commitCurrentRoundAndPromptContinue(source: RoundCommitSource) async {
        let allowFallback = source == .reviewTimeout
        isStickerDecorating = false

        if case .animatedPreview = reviewPhase {
            await commitAnimatedRound(source: source)
            return
        }

        await rebuildComposite()
        if compositePreview == nil, allowFallback {
            await rebuildCompositeUsingRawSlotsOnly()
        }

        guard var session = captureSession,
              let template,
              let mode = session.captureMode,
              let catalogId = session.templateCatalogId
        else {
            if allowFallback {
                showSessionNotice("Could not save this layout. Ask an attendant if you need help.")
                await endGuestSessionToIdle()
            }
            return
        }

        if compositePreview == nil {
            if allowFallback {
                showSessionNotice("Saved your original photos. You can still share or print.")
                guard await rebuildCompositeUsingRawSlotsOnly() != nil else {
                    showSessionNotice("Could not save this layout. Ask an attendant if you need help.")
                    await endGuestSessionToIdle()
                    return
                }
            } else {
                return
            }
        }

        guard let resolvedComposite = compositePreview else { return }
        var editedSlots: [String: UIImage] = [:]
        for slotId in template.orderedSlotIds {
            guard let raw = session.image(forSlot: slotId) else { continue }
            editedSlots[slotId] = await renderSlotImage(slotId: slotId, raw: raw)
        }

        let label = activeManifest.templateCatalogEntry(id: catalogId)?.displayName ?? template.displayName
        let round = SessionCaptureRound(
            captureMode: mode,
            displayLabel: label,
            media: .layout(
                templateCatalogId: catalogId,
                composite: resolvedComposite,
                slotImages: editedSlots,
                slotEditorSnapshots: slotEditorSnapshots,
                stickerPlacements: roundStickerPlacements
            )
        )
        session.appendCompletedRound(round)
        session.clearActiveCapture()
        captureSession = session

        compositePreview = nil
        self.template = nil
        templateLayoutURL = nil
        resetEditorState()
        currentSlotIndex = 0

        finishRoundCommitTransition(source: source)
    }

    private func commitAnimatedRound(source: RoundCommitSource) async {
        guard var session = captureSession,
              let mode = session.captureMode,
              mode.isAnimated,
              let result = pendingAnimatedResult
        else { return }

        do {
            let persistedURL = try persistAnimatedResult(result, mode: mode, sessionId: session.sessionId)
            let media: RoundMediaPayload
            switch mode {
            case .boomerang:
                media = .boomerang(mediaFileURL: persistedURL, poster: result.poster)
            case .gifLoop:
                media = .gifLoop(mediaFileURL: persistedURL, poster: result.poster)
            default:
                return
            }
            let round = SessionCaptureRound(
                captureMode: mode,
                displayLabel: mode.guestDisplayName,
                media: media
            )
            session.appendCompletedRound(round)
            session.clearActiveCapture()
            captureSession = session
            clearAnimatedCaptureDraft()
            resetEditorState()
            finishRoundCommitTransition(source: source)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func finishRoundCommitTransition(source: RoundCommitSource) {
        if source == .reviewTimeout {
            roundCompleteFromReviewTimeout = true
            if !voiceCommandsEnabled {
                showSessionNotice("Time's up — your photos are ready")
            }
        } else {
            roundCompleteFromReviewTimeout = false
        }
        pendingRoundCommitSource = source
        state = .roundComplete
    }

    private func persistAnimatedResult(
        _ result: AnimatedCaptureResult,
        mode: EventTemplate.CaptureMode,
        sessionId: UUID
    ) throws -> URL {
        let ext = result.mediaFileURL.pathExtension
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("PhotoBooth/session-media/\(sessionId.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent("\(mode.rawValue)-\(UUID().uuidString).\(ext)")
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: result.mediaFileURL, to: dest)
        return dest
    }

    private func clearAnimatedCaptureDraft() {
        animatedPreviewURL = nil
        pendingAnimatedResult = nil
        compositePreview = nil
        if case .animatedPreview = reviewPhase {
            reviewPhase = .composite
        }
    }

    @discardableResult
    private func rebuildCompositeUsingRawSlotsOnly() async -> UIImage? {
        guard let session = captureSession, let template else { return nil }
        var rawSlots: [String: UIImage] = [:]
        for slotId in template.orderedSlotIds {
            guard let raw = session.image(forSlot: slotId) else { continue }
            rawSlots[slotId] = raw
        }
        guard !rawSlots.isEmpty else { return nil }
        do {
            let image = try await compositor.composite(
                template: template,
                slotImages: rawSlots,
                templatesDirectory: templateLayoutURL ?? BoothContentPaths.templatesURL,
                eventId: activeManifest.eventId,
                stickerPlacements: roundStickerPlacements,
                stickerAssetsByCatalogId: stickerAssetsForCompositing()
            )
            compositePreview = image
            return image
        } catch {
            return nil
        }
    }

    func takeMorePhotos() {
        guard state == .roundComplete else { return }
        setupContext = SessionSetupContext()
        setupStepsShown = []
        setupChoices = []
        poseInspirationPoses = []
        canSetupGoBack = false
        Task { await advanceSessionSetup(from: .captureMode) }
    }

    func proceedToPrintShare() {
        guard state == .roundComplete, let session = captureSession, !session.completedRounds.isEmpty else { return }
        selectedPrintRoundIds = Set(session.completedRounds.filter(\.isPrintable).map(\.id))
        state = .printShare
        beginSessionShare()
    }

    private func beginSessionShare() {
        shareEnqueueTask?.cancel()
        shareStatusMessage = "Preparing photos for sharing…"
        shareEnqueueTask = Task { [weak self] in
            await self?.exportAndEnqueueSession()
        }
    }

    private func exportAndEnqueueSession() async {
        guard let session = captureSession, !session.completedRounds.isEmpty else { return }

        let config = ObjectStorageConfig.loadFromBundle()
        var payloads: [SessionShareRoundPayload] = []

        for (index, round) in session.completedRounds.enumerated() {
            let label = round.displayLabel.isEmpty ? "Layout \(index + 1)" : round.displayLabel
            switch round.media {
            case .layout(let catalogId, let composite, let slotImages, _, _):
                guard let entry = activeManifest.templateCatalogEntry(id: catalogId) else { continue }
                guard let layoutURL = BoothContentPaths.layoutFileURL(
                    fileName: entry.layoutFileName,
                    eventId: activeManifest.eventId
                ) else { continue }
                guard let loadedTemplate = try? templateLoader.loadTemplate(from: layoutURL) else { continue }
                payloads.append(
                    .layout(
                        roundId: round.id,
                        label: label,
                        template: loadedTemplate,
                        slotImages: slotImages,
                        composite: composite
                    )
                )
            case .boomerang(let url, let poster), .gifLoop(let url, let poster):
                payloads.append(
                    .animated(
                        roundId: round.id,
                        label: label,
                        captureMode: round.captureMode,
                        mediaFileURL: url,
                        poster: poster
                    )
                )
            }
        }

        guard !payloads.isEmpty else {
            shareStatusMessage = "Could not prepare photos for sharing."
            return
        }

        do {
            try await SessionShareCoordinator.prepareAndEnqueue(
                eventId: session.eventId,
                sessionId: session.sessionId,
                rounds: payloads,
                store: offlineQueueStore,
                config: config
            )
            await sessionUploader.requestDrain()
            if config.isConfigured {
                shareStatusMessage = "Upload queued. Photos will sync when online."
            } else {
                shareStatusMessage = "Saved offline. Configure storage keys in Info.plist to enable upload."
            }
            pendingUploadCount = await offlineQueueStore.pendingCount()
        } catch {
            shareStatusMessage = error.localizedDescription
        }
    }

    func donePrintShare() {
        guard state == .printShare else { return }
        state = .feedback
        startFeedbackTimer()
    }

    func submitFeedback(rating: Int, tags: [String]) {
        guard state == .feedback, let session = captureSession else { return }
        let review = SessionReview(
            eventId: eventConfig.eventId,
            sessionId: session.sessionId,
            rating: rating,
            tags: tags
        )
        Task {
            try? await reviewStore.insert(review)
            await refreshReviewSummary()
        }
    }

    func finishFeedback() async {
        guard state == .feedback else { return }
        stopFeedbackTimer()
        await endGuestSessionToIdle()
    }

    func refreshReviewSummary() async {
        reviewSummary = await reviewStore.summary()
    }

    func exitAdminToIdle() async {
        await endGuestSessionToIdle()
    }

    private func endGuestSessionToIdle() async {
        cancelCountdown()
        stopReviewTimer()
        stopFeedbackTimer()
        stopRoundCompleteIdleTimer()
        stopPrintShareIdleTimer()
        sessionNoticeTask?.cancel()
        sessionNoticeTask = nil
        sessionNotice = nil
        compositeRebuildTask?.cancel()
        voicePrintTask?.cancel()
        shareEnqueueTask?.cancel()
        pendingRoundCommitSource = nil
        roundCompleteFromReviewTimeout = false
        if cameraSessionStarted {
            await camera.stopSession()
        }
        resetSession()
        state = .idle
    }

    private func syncPostRoundIdleTimers(from old: BoothState, to new: BoothState) {
        if case .roundComplete = old { stopRoundCompleteIdleTimer() }
        if case .printShare = old { stopPrintShareIdleTimer() }

        if case .roundComplete = new {
            startRoundCompleteIdleTimerIfNeeded()
        }
        if case .printShare = new {
            startPrintShareIdleTimerIfNeeded()
        }
    }

    private func startRoundCompleteIdleTimerIfNeeded() {
        stopRoundCompleteIdleTimer()
        let seconds = KioskSettings.roundCompleteIdleTimeoutSeconds
        guard seconds > 0 else { return }
        roundCompleteSecondsRemaining = seconds
        roundCompleteIdleTimerTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard let remaining = self.roundCompleteSecondsRemaining else { return }
                if remaining <= 1 {
                    self.roundCompleteSecondsRemaining = 0
                    await self.endGuestSessionToIdle()
                    return
                }
                self.roundCompleteSecondsRemaining = remaining - 1
            }
        }
    }

    private func stopRoundCompleteIdleTimer() {
        roundCompleteIdleTimerTask?.cancel()
        roundCompleteIdleTimerTask = nil
        roundCompleteSecondsRemaining = nil
    }

    private func startPrintShareIdleTimerIfNeeded() {
        stopPrintShareIdleTimer()
        let seconds = KioskSettings.printShareIdleTimeoutSeconds
        guard seconds > 0 else { return }
        printShareSecondsRemaining = seconds
        printShareIdleTimerTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard let remaining = self.printShareSecondsRemaining else { return }
                if remaining <= 1 {
                    self.printShareSecondsRemaining = 0
                    await self.endGuestSessionToIdle()
                    return
                }
                self.printShareSecondsRemaining = remaining - 1
            }
        }
    }

    private func stopPrintShareIdleTimer() {
        printShareIdleTimerTask?.cancel()
        printShareIdleTimerTask = nil
        printShareSecondsRemaining = nil
    }

    // MARK: - Editor intents

    func selectStyle(id: String) {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        guard let style = availableStyles.first(where: { $0.id == id }) else { return }
        if !style.isAvailable {
            lastErrorMessage = "Coming soon"
            return
        }
        pushEditorUndo()
        editorSnapshot.styleId = id
        scheduleSlotPreviewRebuild()
    }

    func updateEditorAdjustment(_ keyPath: WritableKeyPath<EditorAdjustments, Double>, value: Double) {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        editorSnapshot.adjustments[keyPath: keyPath] = value
        scheduleSlotPreviewRebuild(debounced: true)
    }

    func beginEditorAdjustmentDrag() {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        pushEditorUndo()
    }

    func updateEditorCrop(zoom: Double? = nil, offsetX: Double? = nil, offsetY: Double? = nil) {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        if let zoom {
            editorSnapshot.crop.zoom = min(max(zoom, 1), 4)
        }
        if let offsetX {
            editorSnapshot.crop.offsetX = min(max(offsetX, -1), 1)
        }
        if let offsetY {
            editorSnapshot.crop.offsetY = min(max(offsetY, -1), 1)
        }
        scheduleSlotPreviewRebuild(debounced: true)
    }

    func beginCropGesture() {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        pushEditorUndo()
    }

    func resetSlotCrop() {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        pushEditorUndo()
        editorSnapshot.crop = .identity
        scheduleSlotPreviewRebuild()
    }

    func autoEnhance() {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase else { return }
        pushEditorUndo()
        editorSnapshot.autoEnhanceEnabled = true
        scheduleSlotPreviewRebuild()
    }

    func undoEditor() {
        guard postCaptureEditEnabled, state == .reviewEdit, case .editingSlot = reviewPhase,
              let previous = editorUndoStack.popLast() else { return }
        editorSnapshot = previous
        scheduleSlotPreviewRebuild()
    }

    func thumbnailForStyle(_ style: StyleDescriptor) async -> UIImage? {
        guard let session = captureSession,
              case .editingSlot(let slotId) = reviewPhase,
              let sample = session.image(forSlot: slotId) else {
            return nil
        }
        return await editor.styleThumbnail(source: sample, style: style)
    }

    func slotAspectRatio(for slotId: String) -> CGFloat? {
        guard let slot = template?.slots.first(where: { $0.id == slotId }) else { return nil }
        guard slot.height > 0 else { return nil }
        return CGFloat(slot.width / slot.height)
    }

    private func snapshot(for slotId: String) -> EditorSnapshot {
        slotEditorSnapshots[slotId] ?? .initial
    }

    private func renderSlotImage(slotId: String, raw: UIImage) async -> UIImage {
        let snap = snapshot(for: slotId)
        let aspect = slotAspectRatio(for: slotId)
        do {
            return try await editor.renderEditedSlot(
                image: raw,
                adjustments: snap.adjustments,
                styleId: snap.styleId,
                applyAutoEnhance: snap.autoEnhanceEnabled,
                crop: snap.crop,
                slotAspectRatio: aspect
            )
        } catch {
            return raw
        }
    }

    private func rebuildSlotPreview(slotId: String) async {
        guard let session = captureSession else { return }
        guard let raw = session.image(forSlot: slotId) else { return }
        isRebuildingSlotPreview = true
        defer { isRebuildingSlotPreview = false }
        let aspect = slotAspectRatio(for: slotId)
        do {
            slotEditPreview = try await editor.renderEditedSlot(
                image: raw,
                adjustments: editorSnapshot.adjustments,
                styleId: editorSnapshot.styleId,
                applyAutoEnhance: editorSnapshot.autoEnhanceEnabled,
                crop: editorSnapshot.crop,
                slotAspectRatio: aspect
            )
        } catch {
            slotEditPreview = raw
        }
    }

    private func scheduleSlotPreviewRebuild(debounced: Bool = false) {
        guard case .editingSlot(let slotId) = reviewPhase else { return }
        slotPreviewRebuildTask?.cancel()
        slotPreviewRebuildTask = Task { [weak self] in
            if debounced {
                try? await Task.sleep(for: .milliseconds(80))
            }
            guard !Task.isCancelled else { return }
            await self?.rebuildSlotPreview(slotId: slotId)
        }
    }

    // MARK: - Capture flow

    private func beginCaptureSequence() {
        cancelCountdown()
        state = .capturing(.countdown(remaining: Self.countdownSeconds))
        countdownTask = Task { [weak self] in
            guard let self else { return }
            try? await self.camera.lockExposureFocusWhiteBalance()
            await self.voiceSession.announceCaptureCountdown { remaining in
                self.state = .capturing(.countdown(remaining: remaining))
            }
            guard !Task.isCancelled else { return }
            await self.fireShutter()
        }
    }

    private func fireShutter() async {
        if captureSession?.captureMode?.isAnimated == true {
            await fireAnimatedCapture()
            return
        }
        state = .capturing(.shutter)
        state = .capturing(.processing)
        do {
            try await camera.lockExposureFocusWhiteBalance()
            let image = try await camera.capturePhoto()
            await handleCapturedImage(image)
        } catch {
            lastErrorMessage = error.localizedDescription
            visionMonitor.resetFramingSpell()
            state = .framing
        }
    }

    private func fireAnimatedCapture() async {
        guard let mode = captureSession?.captureMode, mode.isAnimated else {
            visionMonitor.resetFramingSpell()
            state = .framing
            return
        }

        state = .capturing(.shutter)
        let duration = ClipCaptureConfiguration.recordDurationSeconds
        let progressTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let steps = 20
            for step in 0 ... steps {
                guard !Task.isCancelled else { return }
                let progress = Double(step) / Double(steps)
                if case .capturing = self.state {
                    self.state = .capturing(.recording(progress: min(progress, 1)))
                }
                if step < steps {
                    try? await Task.sleep(nanoseconds: UInt64(duration / Double(steps) * 1_000_000_000))
                }
            }
        }

        do {
            try await camera.lockExposureFocusWhiteBalance()
            let forwardClip = try await camera.recordClip(duration: duration)
            progressTask.cancel()
            state = .capturing(.processing)
            let processed = try await AnimatedMediaProcessor.process(forwardClipURL: forwardClip, mode: mode)
            pendingAnimatedResult = processed
            animatedPreviewURL = processed.mediaFileURL
            compositePreview = processed.poster
            reviewPhase = .animatedPreview(mode)
            visionMonitor.resetFramingSpell()
            state = .reviewEdit
        } catch {
            progressTask.cancel()
            lastErrorMessage = error.localizedDescription
            clearAnimatedCaptureDraft()
            visionMonitor.resetFramingSpell()
            state = .framing
        }
    }

    private func handleCapturedImage(_ image: UIImage) async {
        guard var session = captureSession, let template else {
            visionMonitor.resetFramingSpell()
            state = .framing
            return
        }

        let slotId = retakeSlotId ?? template.orderedSlotIds[currentSlotIndex]
        session.setImage(image, forSlot: slotId)
        captureSession = session
        slotEditorSnapshots.removeValue(forKey: slotId)
        let wasRetake = retakeSlotId != nil
        retakeSlotId = nil

        if session.allSlotsFilled(in: template) {
            await enterReviewEdit()
        } else if wasRetake {
            visionMonitor.resetFramingSpell()
            state = .framing
        } else if let next = template.orderedSlotIds.firstIndex(where: { session.slotImages[$0] == nil }) {
            currentSlotIndex = next
            visionMonitor.resetFramingSpell()
            state = .framing
        } else {
            await enterReviewEdit()
        }
    }

    private func enterReviewEdit() async {
        reviewPhase = .composite
        selectedReviewSlotId = template?.orderedSlotIds.first
        await rebuildComposite()
        state = .reviewEdit
        startReviewTimer()
    }

    private func rebuildComposite() async {
        guard let session = captureSession, let template else { return }
        isRebuildingComposite = true
        defer { isRebuildingComposite = false }

        var editedSlots: [String: UIImage] = [:]
        for slotId in template.orderedSlotIds {
            guard let raw = session.image(forSlot: slotId) else { continue }
            editedSlots[slotId] = await renderSlotImage(slotId: slotId, raw: raw)
        }

        do {
            let placementsForRender = isStickerDecorating ? [] : roundStickerPlacements
            let image = try await compositor.composite(
                template: template,
                slotImages: editedSlots,
                templatesDirectory: templateLayoutURL ?? BoothContentPaths.templatesURL,
                eventId: activeManifest.eventId,
                stickerPlacements: placementsForRender,
                stickerAssetsByCatalogId: stickerAssetsForCompositing()
            )
            compositePreview = image
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func scheduleCompositeRebuild(debounced: Bool = false) {
        compositeRebuildTask?.cancel()
        compositeRebuildTask = Task { [weak self] in
            if debounced {
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard !Task.isCancelled else { return }
            await self?.rebuildComposite()
        }
    }

    private func pushEditorUndo() {
        editorUndoStack.append(editorSnapshot)
        if editorUndoStack.count > 30 {
            editorUndoStack.removeFirst(editorUndoStack.count - 30)
        }
    }

    private func resetEditorState() {
        animatedPreviewURL = nil
        pendingAnimatedResult = nil
        reviewPhase = .composite
        selectedReviewSlotId = nil
        slotEditorSnapshots.removeAll()
        editorSnapshot = .initial
        editorUndoStack.removeAll()
        slotEditPreview = nil
        roundStickerPlacements = []
        isStickerDecorating = false
        selectedStickerInstanceId = nil
        stickerUndoStack.removeAll()
        compositeRebuildTask?.cancel()
        slotPreviewRebuildTask?.cancel()
    }

    // MARK: - Sticker intents

    func setStickerDecoratingActive(_ active: Bool) {
        guard state == .reviewEdit, reviewPhase == .composite, stickersFeatureEnabled else { return }
        isStickerDecorating = active
        if !active {
            selectedStickerInstanceId = nil
        }
        scheduleCompositeRebuild()
    }

    func selectStickerInstance(_ instanceId: UUID?) {
        guard state == .reviewEdit, reviewPhase == .composite else { return }
        selectedStickerInstanceId = instanceId
    }

    func addSticker(catalogId: String) {
        guard state == .reviewEdit, reviewPhase == .composite, isStickerDecorating,
              canAddMoreStickers,
              let template,
              activeManifest.stickerCatalogEntry(id: catalogId) != nil else { return }
        pushStickerUndo()
        let nextZ = (roundStickerPlacements.map(\.zIndex).max() ?? -1) + 1
        let placement = StickerPlacement(
            catalogId: catalogId,
            centerX: CGFloat(template.canvas.widthPx) / 2,
            centerY: CGFloat(template.canvas.heightPx) / 2,
            scale: 1,
            rotationDegrees: 0,
            zIndex: nextZ
        )
        roundStickerPlacements.append(placement)
        selectedStickerInstanceId = placement.instanceId
    }

    func updateStickerPlacement(
        instanceId: UUID,
        centerX: CGFloat? = nil,
        centerY: CGFloat? = nil,
        scale: CGFloat? = nil,
        rotationDegrees: CGFloat? = nil
    ) {
        guard let index = roundStickerPlacements.firstIndex(where: { $0.instanceId == instanceId }) else { return }
        if let centerX { roundStickerPlacements[index].centerX = centerX }
        if let centerY { roundStickerPlacements[index].centerY = centerY }
        if let scale { roundStickerPlacements[index].scale = min(max(scale, 0.25), 4) }
        if let rotationDegrees { roundStickerPlacements[index].rotationDegrees = rotationDegrees }
    }

    func commitStickerPlacementChange(instanceId: UUID) {
        guard roundStickerPlacements.contains(where: { $0.instanceId == instanceId }) else { return }
        guard !isStickerDecorating else { return }
        scheduleCompositeRebuild()
    }

    func beginStickerTransform(instanceId: UUID) {
        guard roundStickerPlacements.contains(where: { $0.instanceId == instanceId }) else { return }
        pushStickerUndo()
        selectedStickerInstanceId = instanceId
    }

    func removeSelectedSticker() {
        guard let id = selectedStickerInstanceId,
              let index = roundStickerPlacements.firstIndex(where: { $0.instanceId == id }) else { return }
        pushStickerUndo()
        roundStickerPlacements.remove(at: index)
        selectedStickerInstanceId = nil
        if !isStickerDecorating {
            scheduleCompositeRebuild()
        }
    }

    func undoStickerChange() {
        guard let previous = stickerUndoStack.popLast() else { return }
        roundStickerPlacements = previous
        selectedStickerInstanceId = nil
        if !isStickerDecorating {
            scheduleCompositeRebuild()
        }
    }

    private func pushStickerUndo() {
        stickerUndoStack.append(roundStickerPlacements)
        if stickerUndoStack.count > 30 {
            stickerUndoStack.removeFirst(stickerUndoStack.count - 30)
        }
    }

    private func stickerAssetsForCompositing() -> [String: CompositorStickerAsset] {
        let catalogIds = Set(roundStickerPlacements.map(\.catalogId))
        var assets: [String: CompositorStickerAsset] = [:]
        for catalogId in catalogIds {
            guard let descriptor = activeManifest.stickerCatalogEntry(id: catalogId),
                  let image = stickerAssetLoader.imageIfPresent(for: descriptor, eventId: activeManifest.eventId) else {
                continue
            }
            assets[catalogId] = CompositorStickerAsset(
                image: image,
                defaultScale: descriptor.resolvedDefaultScale
            )
        }
        return assets
    }

    private func startReviewTimer() {
        stopReviewTimer()
        guard effectiveReviewEditTimeoutEnabled else { return }
        reviewSecondsRemaining = KioskSettings.reviewEditTimeoutSeconds
        reviewTimerTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard let remaining = self.reviewSecondsRemaining else { return }
                if remaining <= 1 {
                    self.reviewSecondsRemaining = 0
                    await self.handleReviewTimeout()
                    return
                }
                self.reviewSecondsRemaining = remaining - 1
            }
        }
    }

    private func stopReviewTimer() {
        reviewTimerTask?.cancel()
        reviewTimerTask = nil
        reviewSecondsRemaining = nil
    }

    private func applyPostCaptureEditDisabledEffects() {
        guard !postCaptureEditEnabled else { return }
        stopReviewTimer()
        if case .editingSlot = reviewPhase {
            cancelSlotEdit()
        }
    }

    private func startFeedbackTimer() {
        stopFeedbackTimer()
        feedbackSecondsRemaining = KioskSettings.feedbackAutoResetSeconds
        feedbackTimerTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard let remaining = self.feedbackSecondsRemaining else { return }
                if remaining <= 1 {
                    self.feedbackSecondsRemaining = 0
                    await self.finishFeedback()
                    return
                }
                self.feedbackSecondsRemaining = remaining - 1
            }
        }
    }

    private func stopFeedbackTimer() {
        feedbackTimerTask?.cancel()
        feedbackTimerTask = nil
        feedbackSecondsRemaining = nil
    }

    private func handleReviewTimeout() async {
        guard postCaptureEditEnabled, state == .reviewEdit, reviewPhase == .composite else { return }
        stopReviewTimer()
        if case .editingSlot = reviewPhase {
            cancelSlotEdit()
        }
        isStickerDecorating = false
        selectedStickerInstanceId = nil
        retakeSlotId = nil
        await commitCurrentRoundAndPromptContinue(source: .reviewTimeout)
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        voiceSession.cancelCaptureAnnouncement()
    }

    private func resetSession() {
        cancelCountdown()
        stopReviewTimer()
        stopFeedbackTimer()
        stopRoundCompleteIdleTimer()
        stopPrintShareIdleTimer()
        compositeRebuildTask?.cancel()
        voicePrintTask?.cancel()
        shareEnqueueTask?.cancel()
        voiceSession.teardown()
        visionMonitor.resetFramingSpell()
        captureSession = nil
        compositePreview = nil
        template = nil
        templateLayoutURL = nil
        poseInspirationPoses = []
        poseGalleryPageIndex = 0
        selectedPrintRoundIds = []
        setupContext = SessionSetupContext()
        setupStepsShown = []
        setupChoices = []
        cameraSessionStarted = false
        currentSlotIndex = 0
        retakeSlotId = nil
        resetEditorState()
    }

    var currentSlotLabel: String {
        guard let template else { return "" }
        if let retakeSlotId { return retakeSlotId }
        guard currentSlotIndex < template.orderedSlotIds.count else { return "" }
        return template.orderedSlotIds[currentSlotIndex]
    }

    var progressText: String {
        if let mode = captureSession?.captureMode, mode.isAnimated {
            return mode.guestDisplayName
        }
        guard let template, let session = captureSession else { return "" }
        let filled = session.filledSlotCount(in: template)
        return "Photo \(min(filled + (state == .framing ? 1 : 0), template.slots.count)) of \(template.slots.count)"
    }

    var isAnimatedCaptureRound: Bool {
        captureSession?.captureMode?.isAnimated == true
    }
}

/// Type alias for architecture doc naming.
typealias BoothStateMachine = BoothViewModel