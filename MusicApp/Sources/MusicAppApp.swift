import SwiftUI
import AVFoundation

@main
struct MusicAppApp: App {
    @StateObject private var player = PlayerManager()
    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }
    var body: some Scene {
        WindowGroup { ContentView().environmentObject(player) }
    }
}
