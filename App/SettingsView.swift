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
            Toggle("Remove filler words (um, uh…)", isOn: $controller.settings.cleanupEnabled)
            Toggle("Keep audio recordings", isOn: $controller.settings.keepAudio)
            Button("Open recordings folder") {
                try? FileManager.default.createDirectory(at: WAVWriter.recordingsFolder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(WAVWriter.recordingsFolder)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
