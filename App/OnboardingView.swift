import SwiftUI
import AVFoundation
import AkouoCore

struct OnboardingView: View {
    @ObservedObject var controller: AppController
    @State private var fnSkipped = false
    @State private var tryText = ""

    private var fnNeedsChange: Bool {
        let value = UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int
        return controller.settings.trigger == .fn && FnKeyUsage.needsChange(appleFnUsageType: value)
    }

    private enum Step: Int, CaseIterable {
        case microphone = 0
        case accessibility = 1
        case fnKey = 2
        case model = 3

        var shortLabel: String {
            switch self {
            case .microphone: "Mic"
            case .accessibility: "Accessibility"
            case .fnKey: "Fn Key"
            case .model: "Ready"
            }
        }
    }

    /// First unmet step, so a revoked permission reopens onboarding at the right place.
    private var step: Step {
        let p = controller.permissions
        if p.microphone != .granted { return .microphone }
        if p.accessibility != .granted || !p.tapActive { return .accessibility }
        if fnNeedsChange && !fnSkipped { return .fnKey }
        return .model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topHeader
                .padding(.horizontal, 26)
                .padding(.top, 22)
                .padding(.bottom, 16)

            Divider().opacity(0.55)

            VStack(alignment: .leading, spacing: 16) {
                switch step {
                case .microphone: microphoneStep
                case .accessibility: accessibilityStep
                case .fnKey: fnKeyStep
                case .model: modelStep
                }
                Spacer(minLength: 0)
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(AkouoTheme.windowBackground)
        .frame(width: 520, height: 440)
    }

    private var topHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                AkouoAppGlyph(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Welcome to Akouo")
                        .font(.system(size: 16, weight: .semibold))
                    Text("100% on-device macOS dictation · No account or cloud")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                ForEach(Step.allCases, id: \.rawValue) { item in
                    let isDone = item.rawValue < step.rawValue
                    let isCurrent = item == step
                    HStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(isDone ? AkouoTheme.readyGreen : (isCurrent ? Color.accentColor : AkouoTheme.subtleFill))
                                .frame(width: 20, height: 20)
                            if isDone {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                            } else {
                                Text("\(item.rawValue + 1)")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(isCurrent ? .white : .secondary)
                            }
                        }
                        Text(item.shortLabel)
                            .font(.system(size: 12, weight: isCurrent ? .semibold : .regular))
                            .foregroundStyle(isCurrent ? .primary : .secondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    if item != Step.allCases.last {
                        Rectangle()
                            .fill(isDone ? AkouoTheme.readyGreen.opacity(0.5) : AkouoTheme.hairline)
                            .frame(height: 1)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var microphoneStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconBadge(systemImage: "mic.fill", tint: .accentColor, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allow Microphone Access")
                        .font(.system(size: 17, weight: .semibold))
                    Text("Akouo listens only while you hold the dictation key.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            SectionCard {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(AkouoTheme.readyGreen)
                    Text("Audio is processed locally on Apple Silicon and discarded immediately after transcription.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
            }

            if controller.permissions.microphone == .denied {
                Text("Microphone access was previously denied. Enable Akouo in System Settings → Privacy & Security → Microphone.")
                    .font(.system(size: 12))
                    .foregroundStyle(AkouoTheme.warningAmber)
                Button("Open Microphone Settings") {
                    open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button("Allow Microphone") {
                    AVCaptureDevice.requestAccess(for: .audio) { _ in
                        Task { @MainActor in controller.refreshPermissions() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    private var accessibilityStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconBadge(systemImage: "accessibility", tint: .accentColor, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Grant Accessibility Access")
                        .font(.system(size: 17, weight: .semibold))
                    Text("Required to hear your global hotkey and paste text into any app.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            SectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("1. Click **Open Accessibility Settings** below.")
                        .font(.system(size: 12.5))
                    Text("2. Turn on the switch next to **Akouo** (or add it with `+`).")
                        .font(.system(size: 12.5))
                    Text("3. This window continues automatically the moment access is granted.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
            }

            HStack(spacing: 12) {
                Button("Open Accessibility Settings") {
                    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                    open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Waiting for permission…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var fnKeyStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconBadge(systemImage: "globe", tint: .orange, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Free Up the Fn Key")
                        .font(.system(size: 17, weight: .semibold))
                    Text("Prevent macOS from opening the emoji picker or system dictation.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
            }

            SectionCard {
                HStack(spacing: 10) {
                    KeycapBadge(label: "Fn 🌐")
                    Text("In Keyboard Settings, set **Press 🌐 key to** → **Do Nothing**.")
                        .font(.system(size: 12.5))
                }
                .padding(14)
            }

            HStack(spacing: 10) {
                Button("Open Keyboard Settings") {
                    open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Skip for Now") {
                    fnSkipped = true
                }
                .controlSize(.large)
            }
        }
    }

    private var modelStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch controller.modelState {
            case .loading:
                HStack(spacing: 12) {
                    IconBadge(systemImage: "arrow.down.circle.fill", tint: .accentColor, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Preparing Speech Model")
                            .font(.system(size: 17, weight: .semibold))
                        Text("Downloading NVIDIA Parakeet TDT 0.6B (~600 MB, first run only)…")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                }
                SectionCard {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Downloading and warming up on Apple Silicon…")
                                .font(.system(size: 12.5, weight: .medium))
                            Text("FluidAudio does not report fine-grained progress, so this may take a couple of minutes.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(14)
                }

            case .failed(let message):
                HStack(spacing: 12) {
                    IconBadge(systemImage: "exclamationmark.triangle.fill", tint: AkouoTheme.errorRed, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Couldn't Load Speech Model")
                            .font(.system(size: 17, weight: .semibold))
                        Text(message)
                            .font(.system(size: 12))
                            .foregroundStyle(AkouoTheme.errorRed)
                    }
                }
                Button("Retry Download") {
                    Task { await controller.loadModel() }
                }
                .buttonStyle(.borderedProminent)

            case .ready:
                HStack(spacing: 10) {
                    IconBadge(systemImage: "checkmark.circle.fill", tint: AkouoTheme.readyGreen, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("You're Ready to Dictate")
                            .font(.system(size: 16, weight: .semibold))
                        HStack(spacing: 5) {
                            Text("Click below, hold")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            KeycapBadge(label: controller.settings.trigger.keycapLabel)
                            Text("and speak.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }

                TextField("Your dictation appears here…", text: $tryText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .lineLimit(2...4)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(AkouoTheme.cardBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(AkouoTheme.hairline, lineWidth: 1)
                    )

                smartFormattingCard

                HStack {
                    Spacer()
                    Button("Finish Setup") {
                        controller.settings.onboardingComplete = true
                        controller.closeOnboarding()
                        controller.showMainWindow(section: .home)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
        }
    }

    @ViewBuilder
    private var smartFormattingCard: some View {
        SectionCard {
            HStack(spacing: 12) {
                IconBadge(systemImage: "sparkles", tint: .indigo, size: 28)
                switch controller.cleanupModelState {
                case .notInstalled:
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Optional: Smart Formatting")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Adds quotes, lists, and self-corrections on-device.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Download (\(controller.settings.cleanupModelTier.sizeText))") {
                        Task { await controller.downloadCleanupModel() }
                    }
                    .controlSize(.small)
                case .downloading(let progress):
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Downloading smart formatting…")
                                .font(.system(size: 12, weight: .medium))
                            Spacer()
                            Text("\(Int(progress * 100))%")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: progress)
                    }
                case .loading:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Loading smart formatting model…")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                case .ready(let manifest):
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Smart Formatting Ready")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("\(manifest.version) (\(manifest.quant))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AkouoTheme.readyGreen)
                case .failed(let message):
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Smart formatting failed")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AkouoTheme.errorRed)
                        Text(message)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Retry") {
                        Task { await controller.downloadCleanupModel() }
                    }
                    .controlSize(.small)
                }
            }
            .padding(12)
        }
    }

    private func open(_ url: String) {
        if let u = URL(string: url) { NSWorkspace.shared.open(u) }
    }
}
