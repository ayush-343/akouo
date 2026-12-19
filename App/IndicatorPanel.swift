import SwiftUI
import AppKit
import AkouoCore

@MainActor final class IndicatorPanel {
    weak var controller: AppController?
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?
    private let state = IndicatorPresentationState()

    // Full-width bottom-edge transparent overlay; ignoresMouseEvents keeps Dock & apps clickable.
    private static let panelHeight: CGFloat = 220

    func update(for phase: SessionPhase) {
        hideTask?.cancel()
        hideTask = nil

        let now = Date.timeIntervalSinceReferenceDate

        switch phase {
        case .recording:
            let wasRecording: Bool
            if case .recording = state.displayPhase { wasRecording = true } else { wasRecording = false }
            if !wasRecording || !state.isVisible {
                state.activationStartedAt = now
            }
            state.outputStartedAt = nil
            state.displayPhase = phase
            state.phaseChangedAt = now
            show()

        case .processing:
            state.outputStartedAt = nil
            state.displayPhase = phase
            state.phaseChangedAt = now
            show()

        case .finished:
            state.outputStartedAt = now
            state.displayPhase = phase
            state.phaseChangedAt = now
            show()
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(760))
                if !Task.isCancelled { self?.hide() }
            }

        case .failed:
            state.outputStartedAt = nil
            state.displayPhase = phase
            state.phaseChangedAt = now
            show()
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1500))
                if !Task.isCancelled { self?.hide() }
            }

        case .idle:
            hide()
        }
    }

    private func show() {
        guard let controller else { return }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let screenFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let targetFrame = NSRect(x: screenFrame.minX, y: screenFrame.minY, width: screenFrame.width, height: Self.panelHeight)
        if state.canvasWidth != screenFrame.width {
            state.canvasWidth = screenFrame.width
        }

        if panel == nil {
            let p = NSPanel(
                contentRect: targetFrame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.contentView = NSHostingView(rootView: IndicatorView(controller: controller, state: state))
            panel = p
        } else if panel?.frame != targetFrame {
            panel?.setFrame(targetFrame, display: false)
        }
        panel?.orderFrontRegardless()
        if !state.isVisible {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.88)) {
                state.isVisible = true
            }
        }
    }

    private func hide() {
        guard panel != nil else { return }
        withAnimation(.easeOut(duration: 0.28)) {
            state.isVisible = false
        }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(310))
            guard !Task.isCancelled, self?.state.isVisible == false else { return }
            self?.state.displayPhase = .idle
            self?.state.activationStartedAt = nil
            self?.state.outputStartedAt = nil
            self?.panel?.orderOut(nil)
        }
    }
}

@MainActor private final class IndicatorPresentationState: ObservableObject {
    @Published var isVisible = false
    @Published var displayPhase: SessionPhase = .idle
    @Published var phaseChangedAt: TimeInterval = Date.timeIntervalSinceReferenceDate
    @Published var activationStartedAt: TimeInterval?
    @Published var outputStartedAt: TimeInterval?
    @Published var canvasWidth: CGFloat = 1440
}

/// Frame-rate-independent motion engine for audio loudness, wave phase, and smooth state blending.
@MainActor private final class IndicatorMotionEngine {
    private(set) var fastLevel: Double = 0
    private(set) var glowLevel: Double = 0
    private(set) var flowPhase: Double = 0
    private(set) var processingBlend: Double = 0
    private(set) var outputBlend: Double = 0
    private(set) var pillWidth: CGFloat = 232
    private var hasInitializedWidth = false
    private var lastTimestamp: TimeInterval?

    func reset() {
        fastLevel = 0
        glowLevel = 0
        processingBlend = 0
        outputBlend = 0
        hasInitializedWidth = false
        lastTimestamp = nil
    }

    func step(rawLevel: Float, phase: SessionPhase, targetPillWidth: CGFloat, now: TimeInterval) {
        let dt: Double
        if let last = lastTimestamp {
            dt = min(max(now - last, 1.0 / 240.0), 1.0 / 20.0)
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = now

        let isRecording: Bool
        if case .recording = phase { isRecording = true } else { isRecording = false }
        let isProcessing = phase == .processing
        let isFinished: Bool
        if case .finished = phase { isFinished = true } else { isFinished = false }

        let targetLevel: Double
        if isRecording {
            // Noise-gate + perceptual curve so normal speech spans the visual range smoothly.
            let floor = 0.012
            let gated = max(0, (Double(rawLevel) - floor) / (1.0 - floor))
            targetLevel = min(1.0, pow(gated * 3.5, 0.62))
        } else {
            targetLevel = 0
        }

        // Silky attack and gentle release so edge-to-edge motion stays fluid and calm.
        let fastRate = targetLevel > fastLevel ? 14.0 : 5.5
        let glowRate = targetLevel > glowLevel ? 8.0 : 3.2

        fastLevel += (targetLevel - fastLevel) * (1.0 - exp(-fastRate * dt))
        glowLevel += (targetLevel - glowLevel) * (1.0 - exp(-glowRate * dt))

        // Smooth morphing between recording, processing, and output ribbon shapes.
        let targetProcessing = isProcessing ? 1.0 : 0.0
        let targetOutput = isFinished ? 1.0 : 0.0
        processingBlend += (targetProcessing - processingBlend) * (1.0 - exp(-6.5 * dt))
        outputBlend += (targetOutput - outputBlend) * (1.0 - exp(-8.0 * dt))

        // Smooth pill width interpolation driven by the motion engine (avoids SwiftUI animation conflicts).
        if !hasInitializedWidth {
            pillWidth = targetPillWidth
            hasInitializedWidth = true
        } else {
            pillWidth += (targetPillWidth - pillWidth) * CGFloat(1.0 - exp(-14.0 * dt))
        }

        // Calm, continuous drift speed across stages.
        let speed: Double
        if isRecording {
            speed = 1.65 + fastLevel * 3.4
        } else if isProcessing {
            speed = 1.45
        } else if isFinished {
            speed = 0.85
        } else {
            speed = 1.0
        }
        flowPhase += dt * speed
    }
}

private struct IndicatorView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var state: IndicatorPresentationState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recordingStart = Date()
    @State private var motion = IndicatorMotionEngine()

    private static let panelHeight: CGFloat = 220
    private static let pillWidth: CGFloat = 232
    private static let pillHeight: CGFloat = 46
    private static let activationDuration: TimeInterval = 0.68
    private static let outputDuration: TimeInterval = 0.76

    var body: some View {
        TimelineView(.animation(paused: !state.isVisible)) { ctx in
            let now = ctx.date.timeIntervalSinceReferenceDate
            let phase = state.displayPhase
            let isRecording = isRecordingPhase(phase)
            let isProcessing = phase == .processing
            let isFinished = isFinishedPhase(phase)
            let isFailed = isFailedPhase(phase)
            let screenWidth = max(640, state.canvasWidth)

            let targetPillWidth = pillWidth(for: phase)
            let _ = motion.step(rawLevel: controller.level, phase: phase, targetPillWidth: targetPillWidth, now: now)
            let fast = motion.fastLevel
            let glow = motion.glowLevel
            let flow = motion.flowPhase
            let processingBlend = motion.processingBlend
            let outputBlend = motion.outputBlend
            let currentPillWidth = motion.pillWidth

            // Stage 1: Activation progress (0 -> 1 over ~0.68s when entering recording).
            let activationT: Double = {
                guard isRecording, let start = state.activationStartedAt else { return 1.0 }
                return clamp01((now - start) / Self.activationDuration)
            }()

            // Stage 4: Output progress (0 -> 1 over ~0.76s when entering finished).
            let outputT: Double = {
                guard isFinished, let start = state.outputStartedAt else { return 0.0 }
                return clamp01((now - start) / Self.outputDuration)
            }()

            // Ribbon smoothly sweeps from center to full screen edges during activation.
            let ribbonSpread = isRecording
                ? easeOutCubic(remap(activationT, from: 0.16, to: 0.86))
                : 1.0
            let controlsAlpha = isRecording
                ? easeOutCubic(remap(activationT, from: 0.44, to: 0.84))
                : 1.0

            let palette = gradientPalette(for: phase, isVoiceEditing: controller.isVoiceEditing)
            let rotation = Angle.radians(now * (isProcessing ? 1.25 : (isFinished ? 0.55 : 0.62 + glow * 0.40)))
            let breath = 0.5 + 0.5 * sin(now * 2.0)
            let effectiveGlow = isRecording
                ? min(1.0, glow + 0.06 * breath)
                : (isProcessing ? 0.28 + 0.10 * breath : (isFinished ? 0.34 * (1.0 - outputT * 0.45) : 0.22))

            ZStack(alignment: .bottom) {
                // Full-width subtle edge-to-edge bottom ambient gradient wash.
                if !isFailed {
                    EdgeToEdgeGradientWash(
                        width: screenWidth,
                        glow: effectiveGlow,
                        ribbonSpread: ribbonSpread,
                        processingBlend: processingBlend,
                        outputBlend: outputBlend,
                        outputT: outputT,
                        phase: flow,
                        palette: palette
                    )
                    .frame(width: screenWidth, height: 112)
                }

                // Full-width subtle silky luminous horizon ribbons spanning edge to edge.
                if !isFailed && !reduceMotion {
                    EdgeToEdgeHorizonRibbons(
                        level: fast,
                        glow: effectiveGlow,
                        phase: flow,
                        pillWidth: currentPillWidth,
                        ribbonSpread: ribbonSpread,
                        processingBlend: processingBlend,
                        outputBlend: outputBlend,
                        outputT: outputT,
                        palette: palette
                    )
                    .frame(width: screenWidth, height: 104)
                }

                // Centered floating pill + optional live preview / style badge above it.
                VStack(spacing: 10) {
                    topAccessoryView(isRecording: isRecording, palette: palette, controlsAlpha: controlsAlpha)

                    // Frosted dark glass capsule — fixed height so the pill never shifts vertically.
                    ZStack {
                        Capsule()
                            .fill(Color(red: 0.06, green: 0.07, blue: 0.12).opacity(0.84))

                        // Soft inner ambient tint responding subtly to voice loudness.
                        Capsule()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        palette[0].opacity(0.12 + 0.16 * fast),
                                        palette[2].opacity(0.08 + 0.10 * effectiveGlow),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 6,
                                    endRadius: 64 + 52 * effectiveGlow
                                )
                            )

                        // Gentle bottom reflection from the edge-to-edge horizon below.
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        .clear,
                                        palette[1].opacity(0.07 + 0.08 * effectiveGlow),
                                        palette[0].opacity(0.13 + 0.11 * effectiveGlow)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        // Crisp subtle top glass sheen.
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.14), .white.opacity(0.02), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        // Refined rotating gradient hairline border.
                        let borderBoost = isRecording && activationT < 0.78
                            ? sin(clamp01(activationT / 0.78) * .pi) * 0.40
                            : (isFinished ? sin(clamp01(outputT / 0.65) * .pi) * 0.42 : 0)
                        Capsule()
                            .strokeBorder(
                                AngularGradient(
                                    colors: palette,
                                    center: .center,
                                    angle: rotation
                                ),
                                lineWidth: 1.1 + 0.5 * fast + borderBoost
                            )
                            .opacity(0.66 + 0.28 * min(1, fast + borderBoost))

                        // Stage 1: Igniting center orb inside the pill.
                        if isRecording && activationT < 0.72 {
                            ActivationCoreOrb(progress: activationT, palette: palette)
                        }

                        // Phase content inside the pill (no implicit cross-fade so phases never stack).
                        pillContent(
                            phase: phase,
                            now: ctx.date,
                            fast: fast,
                            flow: flow,
                            controlsAlpha: controlsAlpha,
                            outputT: outputT,
                            palette: palette
                        )
                        .padding(.horizontal, 18)
                        .transaction { $0.animation = nil }
                    }
                    .frame(width: currentPillWidth, height: Self.pillHeight)
                    .background {
                        // Localized mist behind the pill — in .background so it never alters pill layout height.
                        if processingBlend > 0.01 {
                            Ellipse()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            palette[0].opacity(0.24 + 0.08 * breath),
                                            palette[1].opacity(0.12),
                                            .clear
                                        ],
                                        center: .center,
                                        startRadius: 8,
                                        endRadius: 120
                                    )
                                )
                                .frame(width: 260, height: 92)
                                .opacity(processingBlend)
                        } else if isFailed {
                            Ellipse()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            palette[0].opacity(0.28),
                                            palette[1].opacity(0.12),
                                            .clear
                                        ],
                                        center: .center,
                                        startRadius: 10,
                                        endRadius: (currentPillWidth + 44) / 2
                                    )
                                )
                                .frame(width: currentPillWidth + 44, height: 64)
                        }
                    }
                    .overlay {
                        // Stage 4: Subtle 4-point completion glint on the right side.
                        if isFinished {
                            CompletionSparkle(progress: outputT, palette: palette)
                                .offset(x: currentPillWidth / 2 + 56, y: 12)
                        }
                    }
                    .scaleEffect(reduceMotion ? 1.0 : 1.0 + 0.018 * effectiveGlow)
                    .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 6)
                }
                .padding(.bottom, 22)
            }
            .frame(width: screenWidth, height: Self.panelHeight, alignment: .bottom)
            .opacity(state.isVisible ? 1 : 0)
            .offset(y: state.isVisible ? 0 : 10)
            .animation(.easeOut(duration: 0.18), value: controller.livePreview.isEmpty)
        }
        .onChange(of: state.displayPhase) { _, newPhase in
            if isRecordingPhase(newPhase) {
                recordingStart = Date()
            } else if newPhase == .idle {
                motion.reset()
            }
        }
    }

    @ViewBuilder
    private func topAccessoryView(isRecording: Bool, palette: [Color], controlsAlpha: Double) -> some View {
        if isRecording && !controller.livePreview.isEmpty {
            Text(previewSnippet(controller.livePreview))
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1)
                .truncationMode(.head)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.88))
                        .overlay(
                            Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.22), radius: 8, x: 0, y: 3)
                )
                .frame(maxWidth: 420)
                .opacity(controlsAlpha)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else if isRecording && !controller.isVoiceEditing,
                  let style = controller.activeStyle,
                  style.tone != .natural {
            HStack(spacing: 5) {
                Text(style.badgeLabel)
                if style.aiPolish {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9, weight: .semibold))
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.90))
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.84))
                    .overlay(
                        Capsule().strokeBorder(palette[0].opacity(0.45), lineWidth: 0.85)
                    )
            )
            .opacity(controlsAlpha)
            .transition(.opacity.combined(with: .scale(scale: 0.92)))
        }
    }

    @ViewBuilder
    private func pillContent(
        phase: SessionPhase,
        now: Date,
        fast: Double,
        flow: Double,
        controlsAlpha: Double,
        outputT: Double,
        palette: [Color]
    ) -> some View {
        switch phase {
        case .recording(let handsFree):
            HStack(spacing: 12) {
                if controller.isVoiceEditing {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette[0])
                        .frame(width: 22, height: 22)
                } else if handsFree {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette[0])
                        .frame(width: 22, height: 22)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    RecordingGlyph(level: fast, palette: palette)
                        .frame(width: 22, height: 22)
                }

                IntertwinedVoiceWave(level: fast, phase: flow, palette: palette)
                    .frame(height: 28)

                Text(elapsed(now))
                    .font(.system(size: 12.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(minWidth: 34, alignment: .trailing)
            }
            .opacity(controlsAlpha)
            .scaleEffect(0.94 + 0.06 * controlsAlpha)

        case .processing:
            HStack(spacing: 10) {
                ProcessingSpinner(phase: flow, palette: palette)
                    .frame(width: 18, height: 18)
                Text(controller.isVoiceEditing ? "Editing…" : "Transcribing…")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.94))
            }

        case .finished:
            OutputCompletionContent(progress: outputT, palette: palette)

        case .failed(let error):
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
                Text(message(error))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.94))
                    .lineLimit(1)
            }

        case .idle:
            EmptyView()
        }
    }

    private func pillWidth(for phase: SessionPhase) -> CGFloat {
        switch phase {
        case .recording(let handsFree): handsFree ? 244 : Self.pillWidth
        case .processing: 172
        case .finished: 188
        case .failed(.cantTypeHere): 268
        case .failed: 214
        case .idle: Self.pillWidth
        }
    }

    private func isRecordingPhase(_ phase: SessionPhase) -> Bool {
        if case .recording = phase { return true }
        return false
    }

    private func isFinishedPhase(_ phase: SessionPhase) -> Bool {
        if case .finished = phase { return true }
        return false
    }

    private func isFailedPhase(_ phase: SessionPhase) -> Bool {
        if case .failed = phase { return true }
        return false
    }

    private func gradientPalette(for phase: SessionPhase, isVoiceEditing: Bool) -> [Color] {
        switch phase {
        case .recording where isVoiceEditing, .processing where isVoiceEditing:
            return [
                Color(red: 1.0, green: 0.76, blue: 0.30),  // warm amber-gold
                Color(red: 0.96, green: 0.50, blue: 0.56), // soft coral
                Color(red: 0.72, green: 0.42, blue: 0.96), // soft violet
                Color(red: 1.0, green: 0.76, blue: 0.30)
            ]
        case .recording(let handsFree) where handsFree:
            return [
                Color(red: 0.22, green: 0.88, blue: 0.74), // emerald-aqua
                Color(red: 0.22, green: 0.78, blue: 0.96), // cyan
                Color(red: 0.44, green: 0.50, blue: 0.98), // cobalt
                Color(red: 0.68, green: 0.40, blue: 0.96), // violet
                Color(red: 0.22, green: 0.88, blue: 0.74)
            ]
        case .recording:
            return [
                Color(red: 0.08, green: 0.56, blue: 1.00), // macOS system blue
                Color(red: 0.24, green: 0.76, blue: 0.96), // crisp sky cyan
                Color(red: 0.38, green: 0.48, blue: 0.98), // refined indigo
                Color(red: 0.20, green: 0.68, blue: 0.94), // cool cerulean
                Color(red: 0.08, green: 0.56, blue: 1.00)
            ]
        case .processing:
            return [
                Color(red: 0.30, green: 0.90, blue: 0.96), // serene aqua
                Color(red: 0.40, green: 0.62, blue: 0.98), // sky-indigo
                Color(red: 0.66, green: 0.46, blue: 0.96), // soft lavender
                Color(red: 0.30, green: 0.90, blue: 0.96)
            ]
        case .finished:
            return [
                Color(red: 0.72, green: 0.42, blue: 0.98), // purple-violet (left)
                Color(red: 0.46, green: 0.58, blue: 0.98), // periwinkle (center)
                Color(red: 0.28, green: 0.86, blue: 0.98), // cyan-aqua (right)
                Color(red: 0.72, green: 0.42, blue: 0.98)
            ]
        case .failed:
            return [
                Color(red: 1.0, green: 0.36, blue: 0.42),
                Color(red: 0.98, green: 0.56, blue: 0.30),
                Color(red: 0.92, green: 0.28, blue: 0.48),
                Color(red: 1.0, green: 0.36, blue: 0.42)
            ]
        case .idle:
            return [.clear, .clear, .clear, .clear]
        }
    }

    private func elapsed(_ now: Date) -> String {
        let s = max(0, Int(now.timeIntervalSince(recordingStart)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func previewSnippet(_ text: String) -> String {
        let collapsed = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > 72 else { return collapsed }
        return "…" + String(collapsed.suffix(71))
    }

    private func message(_ e: SessionError) -> String {
        switch e {
        case .noSpeech: "Didn't catch that"
        case .cantTypeHere: "Can't type here — text copied"
        case .micUnavailable: "Mic unavailable"
        case .transcriptionFailed: "Transcription failed"
        case .noSelection: "Select text first"
        case .rewriteFailed: "Couldn't rewrite selection"
        }
    }
}

// MARK: - Subtle Edge-to-Edge Bottom Gradient Wash

private struct EdgeToEdgeGradientWash: View {
    let width: CGFloat
    let glow: Double
    let ribbonSpread: Double
    let processingBlend: Double
    let outputBlend: Double
    let outputT: Double
    let phase: Double
    let palette: [Color]

    var body: some View {
        let shift = CGFloat(sin(phase * 0.35) * 0.08)
        let horizontalColors: [Color] = outputBlend > 0.5
            ? [palette[0], palette[1], palette[2]]
            : [palette[2], palette[3], palette[1], palette[0], palette[2]]

        let baseOpacity = (0.20 + 0.16 * glow + 0.06 * processingBlend + 0.08 * outputBlend)
            * ribbonSpread
            * (outputBlend > 0.01 ? (1.0 - max(0, outputT - 0.65) / 0.35 * 0.55) : 1.0)

        ZStack(alignment: .bottom) {
            // Soft atmospheric gradient rising gently from the very bottom screen edge, edge to edge.
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: horizontalColors,
                        startPoint: UnitPoint(x: 0.0 + shift, y: 0.5),
                        endPoint: UnitPoint(x: 1.0 + shift, y: 0.5)
                    )
                )
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .white.opacity(0.16), location: 0.45),
                            .init(color: .white.opacity(0.58), location: 0.80),
                            .init(color: .white, location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: max(40, width * ribbonSpread), height: 68 + 26 * glow)
                .opacity(baseOpacity)

            // Crisp, subtle luminous hairline along the very bottom pixel edge (full screen width).
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: horizontalColors,
                        startPoint: UnitPoint(x: 0.0 + shift, y: 0.5),
                        endPoint: UnitPoint(x: 1.0 + shift, y: 0.5)
                    )
                )
                .frame(width: max(40, width * ribbonSpread), height: 2.5)
                .opacity(min(0.70, baseOpacity * 2.0))
        }
        .frame(width: width, height: 112, alignment: .bottom)
    }
}

// MARK: - Subtle Edge-to-Edge Silky Horizon Ribbons (All 4 Stages)

private struct EdgeToEdgeHorizonRibbons: View {
    let level: Double
    let glow: Double
    let phase: Double
    let pillWidth: CGFloat
    let ribbonSpread: Double
    let processingBlend: Double
    let outputBlend: Double
    let outputT: Double
    let palette: [Color]

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 0, h > 0, ribbonSpread > 0.01 else { return }

            let centerX = w / 2
            let baselineY = h - 9.0 // Anchored gracefully right along the bottom edge of the screen.

            let shift = CGFloat(sin(phase * 0.35) * 0.06)
            let ribbonColors: [Color] = outputBlend > 0.5
                ? [palette[0], palette[1], palette[2]]
                : [palette[2], palette[3], palette[1], palette[0], palette[2]]
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: ribbonColors),
                startPoint: CGPoint(x: w * shift, y: baselineY),
                endPoint: CGPoint(x: w * (1.0 + shift), y: baselineY)
            )

            let activeMode = max(0, 1.0 - processingBlend - outputBlend)
            let flattenFactor = 1.0 - outputBlend * 0.90
            let outputFade = outputBlend > 0.01 ? (1.0 - max(0, outputT - 0.65) / 0.35 * 0.55) : 1.0

            struct StrandSpec {
                let freq: Double
                let speed: Double
                let ampScale: Double
                let phaseOffset: Double
                let glowWidth: CGFloat
                let coreWidth: CGFloat
                let opacity: Double
            }

            // Three delicate translucent silk waves spanning edge-to-edge.
            let strands: [StrandSpec] = [
                StrandSpec(freq: 2.4, speed: 1.00, ampScale: 1.00, phaseOffset: 0.0, glowWidth: 7.5, coreWidth: 1.4, opacity: 0.62),
                StrandSpec(freq: 3.3, speed: -0.72, ampScale: 0.74, phaseOffset: 1.9, glowWidth: 5.5, coreWidth: 1.1, opacity: 0.44),
                StrandSpec(freq: 1.7, speed: 0.52, ampScale: 0.52, phaseOffset: 3.6, glowWidth: 4.0, coreWidth: 0.85, opacity: 0.28)
            ]

            let halfSpan = (w * 0.5) * ribbonSpread
            let steps = 80
            let flankDist = Double(pillWidth) * 0.54

            for (idx, strand) in strands.enumerated() {
                var path = Path()
                for step in 0...steps {
                    let u = Double(step) / Double(steps) // 0..1 edge to edge
                    let signedU = (u - 0.5) * 2.0        // -1..1
                    let x = centerX + signedU * halfSpan
                    let dx = abs(x - centerX)

                    // Smooth wave amplitude across the entire screen; slightly richer near the pill flanks.
                    let flankLift = exp(-pow((dx - flankDist) / 110.0, 2.0))
                    let centerPresence = 0.45 + 0.55 * exp(-pow(dx / (w * 0.34), 2.0))

                    // Stage 2 (Recording): subtle silky undulations across full width + gentle rise flanking the pill.
                    let activeWave = sin(u * .pi * 2.0 * strand.freq + phase * strand.speed + strand.phaseOffset)
                        * (3.2 + 9.5 * level) * strand.ampScale * centerPresence
                    let activeFlank = (6.0 + 13.0 * level) * flankLift

                    // Stage 3 (Processing): calm, hypnotic edge-to-edge gliding waves dipping gently under the pill.
                    let underPillCalm = 1.0 - 0.55 * exp(-pow(dx / (Double(pillWidth) * 0.58), 2.0))
                    let procWave = sin(u * .pi * 2.0 * (strand.freq * 0.88) + phase * (strand.speed * 0.82) + strand.phaseOffset)
                        * 7.5 * strand.ampScale * underPillCalm

                    // Stage 4 (Output): gentle settling ripple flattening into a sleek bottom aurora bar.
                    let outRipple = sin(u * .pi * 2.0 * 1.5 + phase * 0.55 + strand.phaseOffset)
                        * 1.8 * (1.0 - outputT)

                    let rawOffset = (
                        activeMode * (-activeFlank + activeWave)
                        + processingBlend * (-3.5 + procWave)
                        + outputBlend * (outRipple)
                    ) * flattenFactor

                    let strandBias = Double(idx - 1) * (1.2 * activeMode + 1.8 * processingBlend + 0.4 * outputBlend)
                    // Clamp y so curves stay neatly above the very bottom pixel edge.
                    let y = min(h - 1.5, baselineY + rawOffset + strandBias)

                    if step == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }

                // Soft translucent halo stroke (direct layered strokes avoid expensive per-frame offscreen blurs).
                context.opacity = strand.opacity * (0.14 + 0.12 * glow) * ribbonSpread * outputFade
                context.stroke(
                    path,
                    with: shading,
                    style: StrokeStyle(lineWidth: strand.glowWidth * 1.6, lineCap: .round, lineJoin: .round)
                )
                context.opacity = strand.opacity * (0.28 + 0.20 * glow) * ribbonSpread * outputFade
                context.stroke(
                    path,
                    with: shading,
                    style: StrokeStyle(lineWidth: strand.glowWidth * 0.85, lineCap: .round, lineJoin: .round)
                )

                // Silky gradient strand
                context.opacity = strand.opacity * 0.85 * ribbonSpread * outputFade
                context.stroke(
                    path,
                    with: shading,
                    style: StrokeStyle(lineWidth: strand.coreWidth * 1.45, lineCap: .round, lineJoin: .round)
                )

                // Delicate white specular filament
                context.opacity = strand.opacity * (0.35 + 0.25 * glow) * ribbonSpread * outputFade
                context.stroke(
                    path,
                    with: .color(.white.opacity(0.75)),
                    style: StrokeStyle(lineWidth: strand.coreWidth * 0.55, lineCap: .round, lineJoin: .round)
                )
            }

            // Stage 4 (Output): Subtle travelling light shimmer gliding edge-to-edge across the bottom horizon.
            if outputBlend > 0.05 {
                let sweepY = h - 3.5
                let pulseX = w * easeOutCubic(min(1, outputT * 1.25))
                let pulseFade = sin(clamp01(outputT * 1.25) * .pi) * outputBlend
                if pulseFade > 0.01 {
                    let pulseRect = CGRect(x: pulseX - 90, y: sweepY - 5, width: 180, height: 10)
                    context.opacity = pulseFade * 0.45
                    context.fill(Path(ellipseIn: pulseRect), with: .color(.white))
                }
            }
        }
    }
}

// MARK: - Stage 1: Activation Core Orb

private struct ActivationCoreOrb: View {
    let progress: Double
    let palette: [Color]

    var body: some View {
        let grow = easeOutBack(remap(progress, from: 0.0, to: 0.28))
        let fade = 1.0 - easeOutCubic(remap(progress, from: 0.42, to: 0.70))
        let pulse = 1.0 + 0.14 * sin(progress * .pi * 2.8)

        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.75),
                            palette[3].opacity(0.60),
                            palette[2].opacity(0.32),
                            .clear
                        ],
                        center: .center,
                        startRadius: 1,
                        endRadius: 20
                    )
                )
                .frame(width: 40, height: 40)
                .blur(radius: 5)
                .scaleEffect(max(0.01, grow * pulse))

            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white, Color(red: 0.94, green: 0.74, blue: 1.0), palette[2]],
                        center: .center,
                        startRadius: 0,
                        endRadius: 8
                    )
                )
                .frame(width: 13, height: 13)
                .scaleEffect(max(0.01, grow))
        }
        .opacity(max(0, fade))
    }
}

// MARK: - Stage 2: Recording Glyph & Intertwined Voice Waveform

private struct RecordingGlyph: View {
    let level: Double
    let palette: [Color]

    var body: some View {
        HStack(spacing: 3.5) {
            Capsule()
                .fill(.white.opacity(0.90))
                .frame(width: 2.6, height: 10.5 + 2.2 * level)
            Capsule()
                .fill(.white.opacity(0.90))
                .frame(width: 2.6, height: 10.5 + 2.2 * level)
        }
        .shadow(color: palette[0].opacity(0.42 * level), radius: 3.5)
    }
}

private struct IntertwinedVoiceWave: View {
    let level: Double
    let phase: Double
    let palette: [Color]

    var body: some View {
        Canvas { context, size in
            let midY = size.height / 2
            let width = size.width
            guard width > 0 else { return }

            let gradient = Gradient(colors: Array(palette.prefix(4)))
            let linearShading = GraphicsContext.Shading.linearGradient(
                gradient,
                startPoint: CGPoint(x: 0, y: midY),
                endPoint: CGPoint(x: width, y: midY)
            )

            let layers: [(freq: Double, speed: Double, ampScale: Double, opacity: Double, lineWidth: CGFloat)] = [
                (2.1, 1.00, 1.00, 0.92, 2.0),
                (2.9, -0.80, 0.76, 0.66, 1.6),
                (1.5, 0.55, 0.52, 0.36, 1.2)
            ]

            let baseAmp = max(2.0, (size.height * 0.42) * (0.14 + 0.86 * level))

            for (idx, layer) in layers.enumerated() {
                var path = Path()
                let steps = 40
                for step in 0...steps {
                    let t = Double(step) / Double(steps)
                    let x = t * width
                    let window = pow(sin(.pi * t), 1.45)
                    let angle = t * .pi * 2.0 * layer.freq + phase * layer.speed + Double(idx) * 1.35
                    let y = midY + sin(angle) * baseAmp * layer.ampScale * window
                    if step == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }

                if idx < 2 {
                    context.opacity = layer.opacity * (0.18 + 0.16 * level)
                    context.stroke(
                        path,
                        with: linearShading,
                        style: StrokeStyle(lineWidth: layer.lineWidth * 2.6, lineCap: .round, lineJoin: .round)
                    )
                }

                context.opacity = layer.opacity
                context.stroke(
                    path,
                    with: linearShading,
                    style: StrokeStyle(lineWidth: layer.lineWidth, lineCap: .round, lineJoin: .round)
                )
            }
        }
    }
}

// MARK: - Stage 3: Processing Spinner

private struct ProcessingSpinner: View {
    let phase: Double
    let palette: [Color]

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.10), lineWidth: 2.2)

            Circle()
                .trim(from: 0.08, to: 0.86)
                .stroke(
                    AngularGradient(
                        colors: [.clear, palette[2], palette[1], palette[0]],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 2.3, lineCap: .round)
                )
                .rotationEffect(.radians(phase * 2.2))
                .shadow(color: palette[0].opacity(0.45), radius: 3)
        }
    }
}

// MARK: - Stage 4: Output Completion Content & Sparkle

private struct OutputCompletionContent: View {
    let progress: Double
    let palette: [Color]

    var body: some View {
        let pop = easeOutBack(remap(progress, from: 0.0, to: 0.28))
        let clearFade = 1.0 - easeOutCubic(remap(progress, from: 0.56, to: 0.90))

        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [palette[2], palette[0]],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 19, height: 19)
                    .shadow(color: palette[2].opacity(0.50), radius: 5)

                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }
            .scaleEffect(max(0.01, pop))

            Text("Inserted")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.94))
        }
        .opacity(max(0, clearFade))
        .scaleEffect(0.95 + 0.05 * clearFade)
    }
}

private struct CompletionSparkle: View {
    let progress: Double
    let palette: [Color]

    var body: some View {
        let appear = easeOutCubic(remap(progress, from: 0.08, to: 0.34))
        let fade = 1.0 - easeOutCubic(remap(progress, from: 0.65, to: 1.0))
        let scale = 0.65 + 0.40 * appear

        Image(systemName: "sparkle")
            .font(.system(size: 14, weight: .regular))
            .foregroundStyle(
                LinearGradient(
                    colors: [.white.opacity(0.85), palette[2].opacity(0.75)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .shadow(color: palette[2].opacity(0.60), radius: 4)
            .scaleEffect(scale)
            .opacity(appear * fade * 0.78)
    }
}

// MARK: - Math / Easing Helpers

private func clamp01(_ x: Double) -> Double {
    min(1.0, max(0.0, x))
}

private func remap(_ value: Double, from start: Double, to end: Double) -> Double {
    guard end > start else { return value >= end ? 1.0 : 0.0 }
    return clamp01((value - start) / (end - start))
}

private func easeOutCubic(_ t: Double) -> Double {
    let x = clamp01(t)
    let inv = 1.0 - x
    return 1.0 - inv * inv * inv
}

private func easeOutBack(_ t: Double) -> Double {
    let x = clamp01(t)
    let c1 = 1.70158
    let c3 = c1 + 1.0
    return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)
}
