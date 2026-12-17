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

    private enum Step { case microphone, accessibility, fnKey, model }

    /// First unmet step, so a revoked permission reopens onboarding at the right place.
    private var step: Step {
        let p = controller.permissions
        if p.microphone != .granted { return .microphone }
        if p.accessibility != .granted || !p.tapActive { return .accessibility }
        if fnNeedsChange && !fnSkipped { return .fnKey }
        return .model
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch step {
            case .microphone: microphone
            case .accessibility: accessibility
            case .fnKey: fnKey
            case .model: model
            }
        }
        .padding(24)
        .frame(width: 440, height: 360, alignment: .topLeading)
    }

    private var microphone: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("1. Microphone").font(.title2.bold())
            Text("Akouo listens only while you hold the dictation key. Audio is processed on your Mac.")
            if controller.permissions.microphone == .denied {
                Text("Microphone access was denied. Enable Akouo in System Settings.").foregroundStyle(.secondary)
                Button("Open System Settings") { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") }
            } else {
                Button("Allow") {
                    AVCaptureDevice.requestAccess(for: .audio) { _ in Task { @MainActor in controller.refreshPermissions() } }
                }
            }
        }
    }

    private var accessibility: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("2. Accessibility").font(.title2.bold())
            Text("Akouo needs Accessibility to type into other apps and hear the dictation key.")
            Button("Open System Settings") {
                _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
            }
            Text("This window continues automatically once access is granted.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var fnKey: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("3. Fn key").font(.title2.bold())
            Text("Set 'Press 🌐 key to' → Do Nothing, so Fn doesn't open the emoji picker or system dictation.")
            HStack {
                Button("Open Keyboard Settings") { open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension") }
                Button("Continue") { fnSkipped = true }
            }
        }
    }

    private var model: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("4. Speech model").font(.title2.bold())
            switch controller.modelState {
            case .loading:
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Downloading and loading the speech model (about 600 MB, first run only)…")
                }
                Text("Progress isn't reported in detail, so this may take a few minutes.").font(.footnote).foregroundStyle(.secondary)
            case .failed(let message):
                Text("The model couldn't be loaded: \(message)").foregroundStyle(.red)
                Button("Retry") { Task { await controller.loadModel() } }
            case .ready:
                Text("Try it: hold \(controller.settings.trigger.displayName) and say something.")
                TextField("Your dictation appears here", text: $tryText, axis: .vertical).lineLimit(2...4)
                Divider()
                smartFormattingSection
                Button("Done") {
                    controller.settings.onboardingComplete = true
                    controller.closeOnboarding()
                }
            }
        }
    }

    @ViewBuilder
    private var smartFormattingSection: some View {
        switch controller.cleanupModelState {
        case .notInstalled:
            VStack(alignment: .leading, spacing: 4) {
                Button("Download smart formatting (≈ 0.6 GB)") {
                    Task { await controller.downloadCleanupModel() }
                }
                Text("Optional: adds quotes, lists, and self-corrections on-device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .downloading(let progress):
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: progress)
                Text("Downloading smart formatting… \(Int(progress * 100))%")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading smart formatting…").font(.footnote).foregroundStyle(.secondary)
            }
        case .ready(let manifest):
            Text("Smart formatting ready (\(manifest.version), \(manifest.quant)).")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                Text("Smart formatting failed: \(message)").font(.footnote).foregroundStyle(.red)
                Button("Retry download") { Task { await controller.downloadCleanupModel() } }
            }
        }
    }

    private func open(_ url: String) { NSWorkspace.shared.open(URL(string: url)!) }
}
