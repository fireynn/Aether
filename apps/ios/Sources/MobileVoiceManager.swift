import AVFoundation
import Foundation
import Speech

final class MobileVoiceManager: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var isListening: Bool = false
    @Published var isSpeaking: Bool = false
    @Published var speakingMessageId: String?
    @Published var errorMessage: String?

    private let audioEngine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?

    override init() {
        super.init()
        synthesizer.delegate = self
        if let ru = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")), ru.isAvailable {
            speechRecognizer = ru
        } else {
            speechRecognizer = SFSpeechRecognizer()
        }
    }

    deinit {
        stopListening()
        stopSpeaking()
    }

    func toggleListening(onText: @escaping (String) -> Void) {
        if isListening {
            stopListening()
            return
        }
        errorMessage = nil
        stopSpeaking()

        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard authStatus == .authorized else {
                    self.errorMessage = "Разрешите доступ к распознаванию речи в Настройках iOS."
                    return
                }
                AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        guard granted else {
                            self.errorMessage = "Разрешите доступ к микрофону в Настройках iOS."
                            return
                        }
                        self.beginRecognition(onText: onText)
                    }
                }
            }
        }
    }

    private func beginRecognition(onText: @escaping (String) -> Void) {
        stopListening()

        let recognizer = speechRecognizer ?? SFSpeechRecognizer()
        guard let recognizer = recognizer, recognizer.isAvailable else {
            errorMessage = "Распознавание речи сейчас недоступно."
            return
        }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            errorMessage = "Ошибка аудио-сессии: \(error.localizedDescription)"
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
            request?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            stopListening()
            errorMessage = "Не удалось запустить микрофон: \(error.localizedDescription)"
            return
        }

        isListening = true
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, err in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let result = result {
                    onText(result.bestTranscription.formattedString)
                }
                if err != nil || (result?.isFinal ?? false) {
                    self.stopListening()
                }
            }
        }
    }

    func stopListening() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        if isListening {
            isListening = false
        }
    }

    func toggleSpeak(messageId: String, text: String) {
        if isSpeaking && speakingMessageId == messageId {
            stopSpeaking()
            return
        }
        speak(messageId: messageId, text: text)
    }

    func speak(messageId: String, text: String) {
        stopListening()
        stopSpeaking()

        let cleaned = sanitizeForSpeech(text)
        guard !cleaned.isEmpty else { return }

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers])
        try? session.setActive(true)

        let utterance = AVSpeechUtterance(string: cleaned)
        let hasCyrillic = cleaned.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil
        utterance.voice = AVSpeechSynthesisVoice(language: hasCyrillic ? "ru-RU" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.04

        speakingMessageId = messageId
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        speakingMessageId = nil
    }

    private func sanitizeForSpeech(_ raw: String) -> String {
        var s = raw
        if let regex = try? NSRegularExpression(pattern: "```[\\s\\S]*?```", options: []) {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " фрагмент кода ")
        }
        s = s.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "\n", with: ". ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(s.prefix(3500))
    }

    // MARK: - AVSpeechSynthesizerDelegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            self.isSpeaking = false
            self.speakingMessageId = nil
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            self.isSpeaking = false
            self.speakingMessageId = nil
        }
    }
}
