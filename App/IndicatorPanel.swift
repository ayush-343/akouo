import SwiftUI
import AppKit
import AkouoCore

@MainActor final class IndicatorPanel {
    weak var controller: AppController?
    private var panel: NSPanel?
    private var hideTask: Task<Void, Never>?
    private let state = IndicatorPresentationState()

    private static let panelSize = NSSize(width: 420, height: 196)

    func update(for phase: SessionPhase) {
        hideTask?.cancel()
        hideTask = nil

        switch phase {
        case .recording, .processing:
            state.displayPhase = phase
            show()
        case .failed:
            state.displayPhase = phase
            show()
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1500))
                if !Task.isCancelled { self?.hide() }
            }
        case .idle, .finished:
            hide()
        }
    }

    private func show() {
        guard let controller else { return }
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(origin: .zero, size: Self.panelSize),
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
        }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let frame = screen?.frame, let panel {
            // Keep the centered pill ~100 pt above the bottom of the active screen.
            let x = frame.midX - panel.frame.width / 2
            let y = frame.minY + 116 - panel.frame.height / 2
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        panel?.orderFrontRegardless()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            state.isVisible = true
        }
    }

    private func hide() {
        guard panel != nil else { return }
        withAnimation(.easeOut(duration: 0.22)) {
            state.isVisible = false
        }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, self?.state.isVisible == false else { return }
            self?.panel?.orderOut(nil)
        }
    }
}

@MainActor private final class IndicatorPresentationState: ObservableObject {
    @Published var isVisible = false
    @Published var displayPhase: SessionPhase = .idle
}

/// Frame-rate-independent smoother for audio loudness and continuous animation phase.
@MainActor private final class AudioEnvelope {
    private(set) var fastLevel: Double = 0
    private(set) var glowLevel: Double = 0
    private(set) var flowPhase: Double = 0
    private var lastTimestamp: TimeInterval?

    func reset() {
        fastLevel = 0
        glowLevel = 0
        lastTimestamp = nil
    }

    func step(rawLevel: Float, isRecording: Bool, now: TimeInterval) {
        let dt: Double
        if let last = lastTimestamp {
            dt = min(max(now - last, 1.0 / 240.0), 1.0 / 20.0)
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = now

        let target: Double
        if isRecording {
            // Noise-gate + perceptual curve so normal speech spans the visual range smoothly.
            let floor = 0.012
            let gated = max(0, (Double(rawLevel) - floor) / (1.0 - floor))
            target = min(1.0, pow(gated * 3.8, 0.58))
        } else {
            target = 0
        }

        // Fast attack, fluid release for responsive yet silky motion.
        let fastRate = target > fastLevel ? 18.0 : 7.0
        let glowRate = target > glowLevel ? 10.5 : 3.8

        fastLevel += (target - fastLevel) * (1.0 - exp(-fastRate * dt))
        glowLevel += (target - glowLevel) * (1.0 - exp(-glowRate * dt))

        // Flow speed gently accelerates with speech loudness.
        flowPhase += dt * (2.2 + fastLevel * 5.0)
    }
}

private struct IndicatorView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var state: IndicatorPresentationState
    @State private var recordingStart = Date()
    @State private var envelope = AudioEnvelope()

    private static let pillWidth: CGFloat = 224
    private static let pillHeight: CGFloat = 46

    var body: some View {
        TimelineView(.animation(paused: !state.isVisible)) { ctx in
            let now = ctx.date.timeIntervalSinceReferenceDate
            let isRecording = isRecordingPhase(state.displayPhase)
            let isProcessing = state.displayPhase == .processing
            let isFailed = isFailedPhase(state.displayPhase)

            let _ = envelope.step(rawLevel: controller.level, isRecording: isRecording, now: now)
            let fast = envelope.fastLevel
            let glow = envelope.glowLevel
            let flow = envelope.flowPhase

            let palette = gradientPalette(for: state.displayPhase, isVoiceEditing: controller.isVoiceEditing)
            let rotation = Angle.radians(now * (isProcessing ? 1.8 : 0.75 + glow * 0.6))

            // Gentle idle breathing so the indicator feels alive even in quiet pauses.
            let breath = 0.5 + 0.5 * sin(now * 2.4)
            let effectiveGlow = isRecording
                ? min(1.0, glow + 0.06 * breath)
                : (isProcessing ? 0.28 + 0.14 * breath : 0.25)

            VStack(spacing: 8) {
                if isRecording && !controller.livePreview.isEmpty {
                    Text(previewSnippet(controller.livePreview))
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.head)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.06, green: 0.07, blue: 0.11).opacity(0.84))
                                .overlay(
                                    Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1)
                                )
                        )
                        .frame(maxWidth: 380)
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
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.06, green: 0.07, blue: 0.11).opacity(0.76))
                            .overlay(
                                Capsule().strokeBorder(palette[0].opacity(0.45), lineWidth: 0.8)
                            )
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }

                ZStack {
                    // Outer reactive gradient bloom: expands and brightens smoothly with loudness.
                    Ellipse()
                        .fill(
                            AngularGradient(
                                colors: palette,
                                center: .center,
                                angle: rotation
                            )
                        )
                        .frame(
                            width: 176 + 132 * effectiveGlow,
                            height: 44 + 68 * effectiveGlow
                        )
                        .blur(radius: 18 + 14 * effectiveGlow)
                        .opacity(0.38 + 0.48 * effectiveGlow)

                    // Mid reactive gradient halo: tighter, more saturated glow hugging the pill.
                    Capsule()
                        .fill(
                            AngularGradient(
                                colors: palette,
                                center: .center,
                                angle: -rotation * 0.85
                            )
                        )
                        .frame(
                            width: Self.pillWidth - 10 + 48 * fast,
                            height: Self.pillHeight - 4 + 26 * fast
                        )
                        .blur(radius: 8 + 7 * fast)
                        .opacity(isFailed ? 0.55 : (0.32 + 0.52 * fast))

                    // Main frosted dark capsule with reactive inner gradient wash and animated border.
                    ZStack {
                        Capsule()
                            .fill(Color(red: 0.06, green: 0.07, blue: 0.11).opacity(0.84))

                        // Inner radial gradient that swells inside the pill with voice loudness.
                        Capsule()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        palette[0].opacity(0.32 + 0.35 * fast),
                                        palette[2].opacity(0.18 + 0.22 * effectiveGlow),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 4,
                                    endRadius: 56 + 80 * effectiveGlow
                                )
                            )

                        // Top subtle glass highlight.
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.white.opacity(0.16), .white.opacity(0.02), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                        // Smoothly rotating luminous gradient border.
                        Capsule()
                            .strokeBorder(
                                AngularGradient(
                                    colors: palette,
                                    center: .center,
                                    angle: rotation
                                ),
                                lineWidth: 1.2 + 0.9 * fast
                            )
                            .opacity(0.65 + 0.35 * fast)

                        pillContent(
                            phase: state.displayPhase,
                            now: ctx.date,
                            fast: fast,
                            glow: effectiveGlow,
                            flow: flow,
                            palette: palette
                        )
                        .padding(.horizontal, 16)
                    }
                    .frame(width: pillWidth(for: state.displayPhase), height: Self.pillHeight)
                    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: state.displayPhase)
                    .scaleEffect(1.0 + 0.035 * effectiveGlow)
                }
            }
            .frame(width: 420, height: 196, alignment: .bottom)
            .padding(.bottom, 12)
            .opacity(state.isVisible ? 1 : 0)
            .scaleEffect(state.isVisible ? 1 : 0.88)
            .animation(.easeOut(duration: 0.18), value: controller.livePreview.isEmpty)
        }
        .onChange(of: state.displayPhase) { _, newPhase in
            if isRecordingPhase(newPhase) {
                recordingStart = Date()
            } else if newPhase == .idle {
                envelope.reset()
            }
        }
    }

    @ViewBuilder
    private func pillContent(
        phase: SessionPhase,
        now: Date,
        fast: Double,
        glow: Double,
        flow: Double,
        palette: [Color]
    ) -> some View {
        switch phase {
        case .recording(let handsFree):
            HStack(spacing: 12) {
                if controller.isVoiceEditing {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette[0])
                        .frame(width: 24, height: 24)
                } else {
                    ReactiveGradientOrb(level: fast, glow: glow, palette: palette)
                        .frame(width: 24, height: 24)
                }

                SmoothGradientWave(level: fast, phase: flow, palette: palette)
                    .frame(height: 28)

                HStack(spacing: 5) {
                    if handsFree {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette[0])
                            .transition(.scale.combined(with: .opacity))
                    }
                    Text(elapsed(now))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.82))
                }
            }
        case .processing:
            HStack(spacing: 10) {
                ProcessingOrb(phase: flow, palette: palette)
                    .frame(width: 18, height: 18)
                Text(controller.isVoiceEditing ? "Editing…" : "Transcribing…")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
            }
        case .failed(let error):
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.45))
                Text(message(error))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.94))
                    .lineLimit(1)
            }
        default:
            EmptyView()
        }
    }

    private func pillWidth(for phase: SessionPhase) -> CGFloat {
        switch phase {
        case .recording(let handsFree): handsFree ? 242 : Self.pillWidth
        case .failed(.cantTypeHere): 268
        case .failed: 210
        case .processing: 164
        default: Self.pillWidth
        }
    }

    private func isRecordingPhase(_ phase: SessionPhase) -> Bool {
        if case .recording = phase { return true }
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
                Color(red: 1.0, green: 0.76, blue: 0.28),  // warm amber-gold
                Color(red: 0.98, green: 0.48, blue: 0.52), // luminous coral
                Color(red: 0.72, green: 0.38, blue: 0.96), // vivid violet
                Color(red: 1.0, green: 0.76, blue: 0.28)   // wrap seamlessly
            ]
        case .recording(let handsFree) where handsFree:
            return [
                Color(red: 0.20, green: 0.88, blue: 0.68), // luminous emerald
                Color(red: 0.16, green: 0.78, blue: 0.90), // bright teal-cyan
                Color(red: 0.36, green: 0.54, blue: 0.98), // cobalt blue
                Color(red: 0.56, green: 0.40, blue: 0.96), // soft violet
                Color(red: 0.20, green: 0.88, blue: 0.68)  // wrap seamlessly
            ]
        case .recording:
            return [
                Color(red: 0.22, green: 0.78, blue: 0.98), // bright cyan
                Color(red: 0.40, green: 0.42, blue: 0.98), // electric indigo
                Color(red: 0.68, green: 0.34, blue: 0.98), // vivid violet
                Color(red: 0.96, green: 0.44, blue: 0.72), // luminous rose
                Color(red: 0.22, green: 0.78, blue: 0.98)  // wrap seamlessly
            ]
        case .processing:
            return [
                Color(red: 0.25, green: 0.82, blue: 0.96),
                Color(red: 0.45, green: 0.46, blue: 0.98),
                Color(red: 0.60, green: 0.38, blue: 0.96),
                Color(red: 0.25, green: 0.82, blue: 0.96)
            ]
        case .failed:
            return [
                Color(red: 1.0, green: 0.36, blue: 0.42),
                Color(red: 0.98, green: 0.56, blue: 0.30),
                Color(red: 0.92, green: 0.28, blue: 0.48),
                Color(red: 1.0, green: 0.36, blue: 0.42)
            ]
        default:
            return [.clear, .clear]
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

private struct ReactiveGradientOrb: View {
    let level: Double
    let glow: Double
    let palette: [Color]

    var body: some View {
        ZStack {
            // Soft expanding orb glow
            Circle()
                .fill(
                    RadialGradient(
                        colors: [palette[0], palette[2].opacity(0.6), .clear],
                        center: .center,
                        startRadius: 2,
                        endRadius: 8 + 7 * glow
                    )
                )
                .frame(width: 14 + 12 * glow, height: 14 + 12 * glow)
                .blur(radius: 2 + 2 * glow)

            // Crisp luminous core that scales with voice level
            Circle()
                .fill(
                    LinearGradient(
                        colors: [palette[0], palette[3]],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 8 + 5 * level, height: 8 + 5 * level)
                .overlay(
                    Circle()
                        .fill(.white.opacity(0.45 + 0.35 * level))
                        .frame(width: 3 + 2 * level, height: 3 + 2 * level)
                        .offset(x: -1.5, y: -1.5)
                        .blur(radius: 0.6)
                )
        }
    }
}

private struct ProcessingOrb: View {
    let phase: Double
    let palette: [Color]

    var body: some View {
        Circle()
            .strokeBorder(
                AngularGradient(
                    colors: [palette[0], palette[1], palette[2], .clear],
                    center: .center,
                    angle: .radians(phase * 1.4)
                ),
                lineWidth: 2.2
            )
    }
}

private struct SmoothGradientWave: View {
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

            // Draw 3 layered translucent fluid sine waves with smooth edge tapering.
            let layers: [(freq: Double, speed: Double, ampScale: Double, opacity: Double, lineWidth: Double)] = [
                (2.2, 1.00, 1.00, 0.95, 2.2),
                (3.1, -0.75, 0.72, 0.55, 1.7),
                (1.6, 0.55, 0.50, 0.32, 1.3)
            ]

            let baseAmp = max(1.8, (size.height * 0.44) * (0.12 + 0.88 * level))

            for (idx, layer) in layers.enumerated() {
                var path = Path()
                let steps = 48
                for step in 0...steps {
                    let t = Double(step) / Double(steps)
                    let x = t * width
                    // Smooth Hanning window tapers wave cleanly to 0 at both ends.
                    let window = pow(sin(.pi * t), 1.4)
                    let angle = t * .pi * 2.0 * layer.freq + phase * layer.speed + Double(idx) * 1.1
                    let y = midY + sin(angle) * baseAmp * layer.ampScale * window
                    if step == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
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
