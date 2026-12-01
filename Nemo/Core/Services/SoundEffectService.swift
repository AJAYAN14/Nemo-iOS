import Foundation
import AVFoundation

/// 全局交互反馈音效类型
public enum NemoSoundEffect: String, CaseIterable, Sendable {
    case correct = "correct"
    case error = "error"
    case good = "sound_good"
    case hard = "sound_hard"
    case easy = "sound_easy"
    case other = "sound_other"
}

/// 轻量级交互音效播放引擎
@MainActor
public final class SoundEffectService {
    public static let shared = SoundEffectService()

    private var players: [NemoSoundEffect: AVAudioPlayer] = [:]

    private init() {
        preloadAll()
    }

    /// 预加载核心音效文件至内存缓冲区
    public func preloadAll() {
        for effect in NemoSoundEffect.allCases {
            _ = loadPlayerIfNeeded(for: effect)
        }
    }

    /// 播放指定类型的反馈音效
    public func play(_ effect: NemoSoundEffect) {
        if let isMuted = UserDefaults.standard.object(forKey: "settings_sound_effects_enabled") as? Bool, !isMuted {
            return
        }
        guard let player = loadPlayerIfNeeded(for: effect) else { return }
        if player.isPlaying {
            player.currentTime = 0
        }
        player.play()
    }

    private func loadPlayerIfNeeded(for effect: NemoSoundEffect) -> AVAudioPlayer? {
        if let existing = players[effect] {
            return existing
        }

        let candidateURL = Bundle.main.url(
            forResource: effect.rawValue,
            withExtension: "mp3",
            subdirectory: "Resources/Audio"
        ) ?? Bundle.main.url(
            forResource: effect.rawValue,
            withExtension: "mp3",
            subdirectory: "Audio"
        ) ?? Bundle.main.url(
            forResource: effect.rawValue,
            withExtension: "mp3"
        )

        guard let url = candidateURL,
              let player = try? AVAudioPlayer(contentsOf: url) else {
            return nil
        }

        player.volume = 0.72
        player.prepareToPlay()
        players[effect] = player
        return player
    }
}
