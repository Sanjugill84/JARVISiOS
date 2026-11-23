import SwiftUI

struct ContentViewWrapper: View {
    var body: some View {
        ContentView()
    }
}

// Preview Provider
#Preview {
    ContentViewWrapper()
        .environmentObject(VoiceManager.shared)
        .environmentObject(LocalLLM.shared)
        .environmentObject(ServerSync.shared)
        .environmentObject(LocationManager.shared)
        .environmentObject(CameraManager.shared)
        .environmentObject(JARVISLiveActivityManager.shared)
        .environmentObject(AppSettingsManager.shared)
        .preferredColorScheme(.dark)
}