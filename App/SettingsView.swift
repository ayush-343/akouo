import SwiftUI
import AVFoundation
import AkouoCore

struct SettingsView: View {
    @ObservedObject var controller: AppController
    private let mics = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external],
                                                        mediaType: .audio, position: .unspecified).devices

    var body: some View {
        Form {
            Picker("Dictation key", selection: $controller.settings.trigger) {
                ForEach(TriggerKey.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Picker("Microphone", selection: $controller.settings.micDeviceUID) {
                Text("System default").tag(String?.none)
                ForEach(mics, id: \.uniqueID) { Text($0.localizedName).tag(String?.some($0.uniqueID)) }
            }
            Toggle("Launch at login", isOn: $controller.settings.launchAtLogin)
            Toggle("Smart formatting & filler removal", isOn: $controller.settings.cleanupEnabled)
            smartFormattingRow
            Toggle("Keep audio recordings", isOn: $controller.settings.keepAudio)
            Button("Open recordings folder") {
                try? FileManager.default.createDirectory(at: WAVWriter.recordingsFolder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(WAVWriter.recordingsFolder)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 390)
    }

    @ViewBuilder
    private var smartFormattingRow: some View {
        switch controller.cleanupModelState {
        case .notInstalled:
            VStack(alignment: .leading, spacing: 4) {
                Button("Download smart formatting (≈ 0.6 GB)") {
                    Task { await controller.downloadCleanupModel() }
                }
                Text("Adds quotes, lists, and self-corrections on-device. Filler removal works without it.")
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
                Text("Loading smart formatting model…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .ready(let manifest):
            Text("Smart formatting ready (\(manifest.version), \(manifest.quant))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                Text("Smart formatting unavailable: \(message)")
                    .font(.footnote)
                    .foregroundStyle(.red)
                Button("Download smart formatting (≈ 0.6 GB)") {
                    Task { await controller.downloadCleanupModel() }
                }
            }
        }
    }
}
