//
//  TtsSpeechService.swift
//  Nemo
//

import Foundation
import AVFoundation
import Combine
#if canImport(UIKit)
import UIKit
#endif

/// 全局语音发音单例中枢
@MainActor
public final class TtsSpeechService: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    public static let shared = TtsSpeechService()

    private let synthesizer = AVSpeechSynthesizer()
    private var onFinishedCallback: (() -> Void)?
    private var queuedUtterances: [AVSpeechUtterance] = []

    @Published public private(set) var isSpeaking: Bool = false
    @Published public private(set) var currentSpeakingText: String? = nil
    @Published public private(set) var currentPlayingId: String? = nil

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// 配置并激活音频播放会话
    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // 忽略非致命音频会话激活异常
        }
        #endif
    }

    /// 释放音频会话
    private func deactivateAudioSession() {
        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // 忽略非致命音频会话释放异常
        }
        #endif
    }

    private func makeUtterance(text: String, language: String) -> AVSpeechUtterance? {
        let cleaned = FuriganaParser.stripAnnotations(text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        let utterance = AVSpeechUtterance(string: cleaned)
        let selectedVoiceName: String
        if language.lowercased().hasPrefix("ja") {
            selectedVoiceName = UserDefaults.standard.string(forKey: "settings_tts_voice_name") ?? "Kyoko"
        } else {
            selectedVoiceName = UserDefaults.standard.string(forKey: "settings_tts_chinese_voice_name") ?? "Tingting"
        }

        let storedSpeed = UserDefaults.standard.double(forKey: "settings_tts_speed")
        let rateMultiplier = storedSpeed > 0 ? storedSpeed : 1.0
        let storedPitch = UserDefaults.standard.double(forKey: "settings_tts_pitch")
        let pitchMultiplier = storedPitch > 0 ? storedPitch : 1.0

        let defaultRate = Double(AVSpeechUtteranceDefaultSpeechRate)
        utterance.rate = Float(min(max(rateMultiplier * defaultRate, Double(AVSpeechUtteranceMinimumSpeechRate)), Double(AVSpeechUtteranceMaximumSpeechRate)))
        utterance.pitchMultiplier = Float(min(max(pitchMultiplier, 0.5), 2.0))

        if let voice = AVSpeechSynthesisVoice.speechVoices().first(where: {
            $0.language.lowercased().hasPrefix(language.prefix(2).lowercased()) &&
            ($0.name.localizedCaseInsensitiveContains(selectedVoiceName) || $0.identifier.localizedCaseInsensitiveContains(selectedVoiceName))
        }) {
            utterance.voice = voice
        } else if let fallbackVoice = AVSpeechSynthesisVoice(language: language.hasPrefix("ja") ? "ja-JP" : "zh-CN") {
            utterance.voice = fallbackVoice
        }

        return utterance
    }

    /// 朗读指定单语文本（支持同文本或同 ID 再次点击暂停）
    public func speak(
        text: String,
        language: String = "ja-JP",
        id: String? = nil,
        completion: (() -> Void)? = nil
    ) {
        if let id, currentPlayingId == id, isSpeaking {
            stop()
            completion?()
            return
        }

        stop()

        guard let utterance = makeUtterance(text: text, language: language) else {
            completion?()
            return
        }

        self.onFinishedCallback = completion
        self.isSpeaking = true
        self.currentSpeakingText = text
        self.currentPlayingId = id ?? text
        self.queuedUtterances = [utterance]

        configureAudioSession()
        synthesizer.speak(utterance)
    }

    /// 顺序朗读日语与中文释义（正在播放同 ID 时再次点击则停止）
    public func speakBilingual(
        japanese: String,
        chinese: String?,
        id: String,
        completion: (() -> Void)? = nil
    ) {
        if currentPlayingId == id, isSpeaking {
            stop()
            completion?()
            return
        }

        stop()

        var utterances: [AVSpeechUtterance] = []
        if let jpUtterance = makeUtterance(text: japanese, language: "ja-JP") {
            utterances.append(jpUtterance)
        }
        if let chinese, let cnUtterance = makeUtterance(text: chinese, language: "zh-CN") {
            utterances.append(cnUtterance)
        }

        guard !utterances.isEmpty else {
            completion?()
            return
        }

        self.onFinishedCallback = completion
        self.isSpeaking = true
        self.currentSpeakingText = japanese
        self.currentPlayingId = id
        self.queuedUtterances = utterances

        configureAudioSession()
        for utterance in utterances {
            synthesizer.speak(utterance)
        }
    }

    /// 立即停止发音
    public func stop() {
        self.queuedUtterances.removeAll()
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        currentSpeakingText = nil
        currentPlayingId = nil
        let callback = onFinishedCallback
        onFinishedCallback = nil
        callback?()
        deactivateAudioSession()
    }

    // MARK: - AVSpeechSynthesizerDelegate

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard let index = self.queuedUtterances.firstIndex(where: { $0 === utterance }) else { return }
            self.queuedUtterances.remove(at: index)
            guard self.queuedUtterances.isEmpty else { return }
            self.isSpeaking = false
            self.currentSpeakingText = nil
            self.currentPlayingId = nil
            let callback = self.onFinishedCallback
            self.onFinishedCallback = nil
            callback?()
            self.deactivateAudioSession()
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.queuedUtterances.contains(where: { $0 === utterance }) else { return }
            self.queuedUtterances.removeAll()
            self.isSpeaking = false
            self.currentSpeakingText = nil
            self.currentPlayingId = nil
            let callback = self.onFinishedCallback
            self.onFinishedCallback = nil
            callback?()
            self.deactivateAudioSession()
        }
    }
}
