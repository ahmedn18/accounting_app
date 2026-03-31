import AudioToolbox
import Foundation

@MainActor
final class EntrySuccessFeedbackPlayer {
    static let shared = EntrySuccessFeedbackPlayer()

    private var soundID: SystemSoundID = 0

    private init() {
        loadSoundIfNeeded()
    }

    deinit {
        if soundID != 0 {
            AudioServicesDisposeSystemSoundID(soundID)
        }
    }

    func play() {
        loadSoundIfNeeded()
        guard soundID != 0 else {
            return
        }

        AudioServicesPlaySystemSound(soundID)
    }

    private func loadSoundIfNeeded() {
        guard soundID == 0,
              let url = Bundle.main.url(forResource: "entry-success", withExtension: "wav") else {
            return
        }

        AudioServicesCreateSystemSoundID(url as CFURL, &soundID)
    }
}
