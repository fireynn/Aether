import Foundation
import AVFoundation

/// Keeps local HTTP/Proxy NWListeners alive in the background on sideloaded iOS builds
/// by maintaining a zero-volume silent audio loop mixed with other audio.
final class BackgroundKeeper: ObservableObject {
    @Published var isActive: Bool = false
    @Published var lastError: String?

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var interruptionObserver: NSObjectProtocol?

    init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleInterruption(notification)
        }
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        stop()
    }

    func toggle() {
        if isActive {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard !isActive else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playback,
                mode: .default,
                options: [.mixWithOthers]
            )
            try session.setActive(true)

            let audioEngine = AVAudioEngine()
            let node = AVAudioPlayerNode()
            audioEngine.attach(node)

            guard let format = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8000) else {
                lastError = "Не удалось создать тихий аудиобуфер"
                return
            }
            buffer.frameLength = 8000
            if let channelData = buffer.floatChannelData {
                memset(channelData[0], 0, Int(buffer.frameLength) * MemoryLayout<Float>.size)
            }

            audioEngine.connect(node, to: audioEngine.mainMixerNode, format: format)
            audioEngine.mainMixerNode.outputVolume = 0.0
            try audioEngine.start()

            node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            node.play()

            self.engine = audioEngine
            self.playerNode = node
            self.isActive = true
            self.lastError = nil
        } catch {
            self.lastError = error.localizedDescription
            self.isActive = false
        }
    }

    func stop() {
        playerNode?.stop()
        engine?.stop()
        playerNode = nil
        engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isActive = false
    }

    private func handleInterruption(_ notification: Notification) {
        guard isActive,
              let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        if type == .ended {
            try? AVAudioSession.sharedInstance().setActive(true)
            try? engine?.start()
            playerNode?.play()
        }
    }
}
