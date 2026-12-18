import SwiftUI
import Combine
import AVFoundation
import ServiceManagement
import AkouoCore
import Sparkle

enum ModelState: Equatable { case loading, ready, failed(String) }

enum CleanupModelState: Equatable {
    case notInstalled
    case downloading(Double)
    case loading
    case ready(ModelManifest)
    case failed(String)
}

@MainActor final class AppController: ObservableObject {
    @Published private(set) var phase: SessionPhase = .idle
    @Published private(set) var livePreview: String = ""
    @Published private(set) var isVoiceEditing: Bool = false
    @Published private(set) var activeStyle: ResolvedAppStyle?
    @Published private(set) var permissions = PermissionState(microphone: .notDetermined, accessibility: .notDetermined, tapActive: false)
    @Published private(set) var modelState: ModelState = .loading
    @Published private(set) var cleanupModelState: CleanupModelState = .notInstalled
    @Published private(set) var history = DictationHistory()
    @Published var settings: AppSettings { didSet { settingsChanged(from: oldValue) } }

    private(set) var recorder: MicrophoneRecorder!
    private var transcriber: ParakeetTranscriber?
    private var session: DictationSession?
    private var monitor: HotkeyMonitor?
    private var gesture = HotkeyGesture()
    private var voiceEditGesture = HotkeyGesture()
    private var sessionObservers: Set<AnyCancellable> = []
    private var modelLoadTask: Task<Void, Never>?
    private var pollTimer: Timer?
    private var windows: [String: NSWindow] = [:]
    private let cleanupStore = CleanupModelStore()
    private let cleanerRouter = CleanerRouter()
    private let rewriterRouter = RewriterRouter()
    let indicator = IndicatorPanel()
    /// nil until a real Sparkle public key replaces the placeholder in project.yml.
    let updater: SPUStandardUpdaterController? = {
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        guard let key, !key.isEmpty, key != "REPLACE_WITH_SPARKLE_PUBLIC_KEY" else { return nil }
        return SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    }()

    var level: Float { recorder?.level ?? 0 }
    var tapActive: Bool { permissions.tapActive }

    init() {
        ModelSource.apply()
        settings = AppSettings.load(from: .standard)
        recorder = makeRecorder()
        indicator.controller = self
        // Deferred: windows must not be created while SwiftUI is still building the scene.
        Task { @MainActor in
            refreshPermissions()
            if permissions.needsOnboarding || !settings.onboardingComplete { showOnboarding() }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPermissions() }
        }
        scheduleModelLoad()
        Task { await loadCleanupModelIfInstalled() }
    }

    // MARK: Model

    func scheduleModelLoad() {
        modelLoadTask?.cancel()
        modelLoadTask = Task { [weak self] in
            await self?.loadModel()
        }
    }

    func loadModel() async {
        let choice = settings.asrModel
        modelState = .loading
        do {
            // FluidAudio reports no fine-grained progress, so the UI shows an indeterminate spinner.
            let transcriber = try await ParakeetTranscriber.load(choice: choice) { _ in }
            try Task.checkCancellation()
            await transcriber.warmUp()
            guard !Task.isCancelled, settings.asrModel == choice else { return }
            self.transcriber = transcriber
            rebuildSession()
            modelState = .ready
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, settings.asrModel == choice else { return }
            NSLog("Akouo: model load failed: \(error)")
            modelState = .failed(error.localizedDescription)
        }
    }

    func loadCleanupModelIfInstalled() async {
        let tier = settings.cleanupModelTier
        guard let (url, manifest) = cleanupStore.installed(tier: tier) else {
            cleanupModelState = .notInstalled
            await cleanerRouter.setQwen(nil)
            await rewriterRouter.setQwen(nil)
            return
        }
        await loadCleanupModel(url: url, manifest: manifest)
    }

    func downloadCleanupModel() async {
        switch cleanupModelState {
        case .downloading, .loading: return
        default: break
        }
        let tier = settings.cleanupModelTier
        cleanupModelState = .downloading(0)
        do {
            let (url, manifest) = try await cleanupStore.download(tier: tier) { [weak self] fraction in
                Task { @MainActor [weak self] in
                    if case .downloading = self?.cleanupModelState {
                        self?.cleanupModelState = .downloading(fraction)
                    }
                }
            }
            await loadCleanupModel(url: url, manifest: manifest)
        } catch {
            NSLog("Akouo: cleanup model download failed: \(error)")
            cleanupModelState = .failed(error.localizedDescription)
        }
    }

    private func loadCleanupModel(url: URL, manifest: ModelManifest) async {
        cleanupModelState = .loading
        do {
            let cleaner = try await Task.detached(priority: .userInitiated) {
                let q = try QwenCleaner(modelURL: url, manifest: manifest)
                await q.warmUp()
                return q
            }.value
            await cleanerRouter.setQwen(cleaner)
            await rewriterRouter.setQwen(cleaner)
            cleanupModelState = .ready(manifest)
        } catch {
            NSLog("Akouo: cleanup model load failed: \(error)")
            await cleanerRouter.setQwen(nil)
            await rewriterRouter.setQwen(nil)
            cleanupModelState = .failed(error.localizedDescription)
        }
    }

    func removeCleanupModel() async {
        let tier = settings.cleanupModelTier
        await cleanerRouter.setQwen(nil)
        await rewriterRouter.setQwen(nil)
        do {
            try cleanupStore.removeInstalled(tier: tier)
            cleanupModelState = .notInstalled
        } catch {
            NSLog("Akouo: failed to remove cleanup model: \(error)")
            cleanupModelState = .failed(error.localizedDescription)
        }
    }

    func copyHistoryItem(_ item: DictationHistoryItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.text, forType: .string)
    }

    func clearHistory() {
        history.clear()
    }

    private func makeRecorder() -> MicrophoneRecorder {
        MicrophoneRecorder(deviceUID: settings.micDeviceUID, onLimitReached: { [weak self] in
            Task { @MainActor in self?.limitReached() }
        })
    }

    private func rebuildSession() {
        guard let transcriber else { return }
        cancelActiveDictation()
        recorder = makeRecorder()
        let pasteboard = SystemPasteboard()
        let keys = SystemKeys()
        let inserter = TextInserter(pasteboard: pasteboard, keys: keys, secure: SystemSecureInput())
        let selectionReader = SelectionReader(pasteboard: pasteboard, keys: keys)
        let session = DictationSession(
            audio: recorder,
            transcriber: transcriber,
            cleaner: cleanerRouter,
            inserter: inserter,
            rewriter: rewriterRouter,
            selectionReader: selectionReader,
            livePreviewEnabled: { AppSettings.load(from: .standard).livePreviewEnabled }
        )
        session.onSaveAudio = { [weak self] samples in
            guard self?.settings.keepAudio == true else { return }
            Task.detached(priority: .utility) { WAVWriter.saveRecording(samples) }
        }
        self.session = session
        sessionObservers.removeAll()
        session.$phase.sink { [weak self] in self?.phaseChanged($0) }.store(in: &sessionObservers)
        session.$livePreview.sink { [weak self] in self?.livePreview = $0 }.store(in: &sessionObservers)
        session.$isVoiceEditing.sink { [weak self] in self?.isVoiceEditing = $0 }.store(in: &sessionObservers)
    }

    // MARK: Permissions and hotkey

    func refreshPermissions() {
        let mic: Permission
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: mic = .granted
        case .notDetermined: mic = .notDetermined
        default: mic = .denied
        }
        let trusted = AXIsProcessTrusted()
        if trusted && monitor == nil { startMonitor() }
        if !trusted && monitor != nil { stopMonitor() }
        let new = PermissionState(microphone: mic, accessibility: trusted ? .granted : .denied,
                                  tapActive: trusted && monitor != nil)
        let wasNeeded = permissions.needsOnboarding
        permissions = new
        if settings.onboardingComplete && new.needsOnboarding && !wasNeeded { showOnboarding() }
    }

    private func startMonitor() {
        let monitor = HotkeyMonitor(
            trigger: settings.trigger,
            secondaryTrigger: settings.voiceEditTrigger,
            onEvent: { [weak self] event in
                Task { @MainActor in self?.route(event) }
            },
            onSecondaryEvent: { [weak self] event in
                Task { @MainActor in self?.routeVoiceEdit(event) }
            }
        )
        if monitor.start() { self.monitor = monitor }
    }

    private func cancelActiveDictation() {
        guard let session else { return }
        Task { await session.handle(.cancel) }
    }

    private func stopMonitor() {
        cancelActiveDictation()
        monitor?.stop()
        monitor = nil
        gesture.reset()
        voiceEditGesture.reset()
    }

    private func route(_ event: HotkeyEvent) {
        guard session != nil, let action = gesture.handle(event) else { return }
        Task { await session?.handle(action) }
    }

    private func routeVoiceEdit(_ event: HotkeyEvent) {
        guard session != nil, let action = voiceEditGesture.handle(event) else { return }
        Task { await session?.handleVoiceEdit(action) }
    }

    private func limitReached() {
        Task { await session?.limitReached() }
    }

    private func phaseChanged(_ new: SessionPhase) {
        let wasRecording: Bool
        if case .recording = phase { wasRecording = true } else { wasRecording = false }
        phase = new
        switch new {
        case .recording:
            if !wasRecording {
                let ctx = AppContextDetector.current()
                let resolved = AppContextFormatter.resolve(
                    context: ctx,
                    categoryStyles: settings.categoryStyles,
                    categoryAIPolish: settings.categoryAIPolish,
                    bundleOverrides: settings.appStyleOverrides
                )
                activeStyle = settings.appAwareFormatting ? resolved : nil
                Task { await cleanerRouter.setActiveContext(ctx) }
            }
        case .finished(let text):
            history.record(text)
            activeStyle = nil
            gesture.reset()
            voiceEditGesture.reset()
        case .idle, .failed:
            activeStyle = nil
            gesture.reset()
            voiceEditGesture.reset()
        case .processing:
            break
        }
        indicator.update(for: new)
    }

    // MARK: Settings

    private func settingsChanged(from old: AppSettings) {
        if settings.voiceEditTrigger == settings.trigger {
            settings.voiceEditTrigger = nil
            return
        }
        settings.save(to: .standard)
        if settings.trigger != old.trigger || settings.voiceEditTrigger != old.voiceEditTrigger {
            stopMonitor()
            refreshPermissions()
        }
        if settings.micDeviceUID != old.micDeviceUID { rebuildSession() }
        if settings.asrModel != old.asrModel {
            cancelActiveDictation()
            scheduleModelLoad()
        }
        if settings.cleanupModelTier != old.cleanupModelTier {
            Task { await loadCleanupModelIfInstalled() }
        }
        if settings.launchAtLogin != old.launchAtLogin {
            do {
                if settings.launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch { NSLog("Akouo: launch at login failed: \(error)") }
        }
    }

    // MARK: Windows

    func showOnboarding() { show("onboarding", title: "Welcome to Akouo", size: NSSize(width: 440, height: 360), OnboardingView(controller: self)) }
    func showSettings() { show("settings", title: "Akouo Settings", size: NSSize(width: 520, height: 540), SettingsView(controller: self)) }
    func showAbout() { show("about", title: "About Akouo", size: NSSize(width: 380, height: 390), AboutView()) }

    private func show<V: View>(_ id: String, title: String, size: NSSize, _ view: V) {
        if let w = windows[id], w.isVisible {
            w.makeKeyAndOrderFront(nil)
        } else {
            let host = NSHostingController(rootView: view)
            host.sizingOptions = []  // fixed-size windows; automatic sizing loops on constraint updates
            let w = NSWindow(contentViewController: host)
            w.setContentSize(size)
            w.title = title
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            windows[id] = w
            w.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func closeOnboarding() { windows["onboarding"]?.close() }
}

/// Routes cleanup dynamically: Passthrough when off, QwenCleaner when installed, FillerCleaner otherwise.
private actor CleanerRouter: Cleaner {
    private var qwen: QwenCleaner?
    private var capturedContext: ActiveAppContext?
    private let filler = FillerCleaner()
    private let passthrough = PassthroughCleaner()

    func setQwen(_ cleaner: QwenCleaner?) {
        self.qwen = cleaner
    }

    func setActiveContext(_ context: ActiveAppContext?) {
        self.capturedContext = context
    }

    func clean(_ text: String) async -> String {
        let settings = AppSettings.load(from: .standard)
        let cleaned: String
        if !settings.cleanupEnabled {
            cleaned = await passthrough.clean(text)
        } else if let qwen {
            cleaned = await qwen.clean(text)
        } else {
            cleaned = await filler.clean(text)
        }
        var output = VocabularyReplacer.apply(cleaned, entries: settings.vocabulary)
        guard settings.appAwareFormatting else { return output }

        let context: ActiveAppContext
        if let captured = capturedContext {
            context = captured
        } else {
            context = await MainActor.run { AppContextDetector.current() }
        }
        let resolved = AppContextFormatter.resolve(
            context: context,
            categoryStyles: settings.categoryStyles,
            categoryAIPolish: settings.categoryAIPolish,
            bundleOverrides: settings.appStyleOverrides
        )
        if resolved.aiPolish, let qwen, let polished = await qwen.polishTone(output, style: resolved.tone) {
            output = VocabularyReplacer.apply(polished, entries: settings.vocabulary)
        }
        let protectedTerms = Set(settings.vocabulary.map { $0.cleanReplacement.lowercased() }.filter { !$0.isEmpty })
        return AppContextFormatter.format(output, tone: resolved.tone, protectedTerms: protectedTerms)
    }
}

/// Routes Voice Edit commands: QwenCleaner when installed, RuleTextRewriter fallback otherwise.
private actor RewriterRouter: TextRewriting {
    private var qwen: QwenCleaner?
    private let rule = RuleTextRewriter()

    func setQwen(_ cleaner: QwenCleaner?) {
        self.qwen = cleaner
    }

    func rewrite(selection: String, instruction: String) async -> String? {
        if let qwen, let result = await qwen.rewrite(selection: selection, instruction: instruction) {
            return result
        }
        return await rule.rewrite(selection: selection, instruction: instruction)
    }
}

enum WAVWriter {
    static var recordingsFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Akouo/recordings", isDirectory: true)
    }

    /// 16 kHz mono 16-bit PCM.
    static func saveRecording(_ samples: [Float]) {
        let pcm = samples.map { Int16(max(-1, min(1, $0)) * Float(Int16.max)) }
        var data = Data()
        data.reserveCapacity(44 + pcm.count * 2)
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + pcm.count * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(16000)); put(UInt32(32000)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(UInt32(pcm.count * 2))
        data.append(contentsOf: pcm.withUnsafeBytes { Data($0) })  // Int16 is little-endian on all Apple Silicon/Intel Macs
        let folder = recordingsFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        try? data.write(to: folder.appendingPathComponent("\(name).wav"))
    }
}
