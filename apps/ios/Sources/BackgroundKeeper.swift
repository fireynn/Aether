import Foundation
import AVFoundation
import UIKit

/// Keeps local HTTP/Proxy NWListeners and active AI streaming requests alive in the background
/// on sideloaded iOS builds by maintaining an inaudible (-96 dB) continuous audio loop mixed
/// with other apps (never interrupts music/calls) and automatically recovering from interruptions.
final class BackgroundKeeper: ObservableObject {
    @Published var isActive: Bool = false
    @Published var lastError: String?

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var shouldStayActive: Bool = false
    private var isSuspendedForVoice: Bool = false
    private var observers: [NSObjectProtocol] = []

    init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            self?.handleInterruption(notification)
        })

        observers.append(nc.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.recoverIfNeeded()
        })

        observers.append(nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            self?.recoverIfNeeded()
        })

        observers.append(nc.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.recoverIfNeeded()
        })

        observers.append(nc.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.recoverIfNeeded()
        })

        observers.append(nc.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.recoverIfNeeded()
        })
    }

    deinit {
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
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
        shouldStayActive = true
        if isActive, let engine = engine, engine.isRunning {
            return
        }
        startEngineInternal()
    }

    /// Temporarily yields AVAudioSession to microphone / Live Voice so routeChange does not crash AVAudioEngine.
    func suspendForMicrophone() {
        isSuspendedForVoice = true
        playerNode?.stop()
        engine?.stop()
        playerNode = nil
        engine = nil
        isActive = false
    }

    /// Resumes background audio keep-alive after microphone / Live Voice closes.
    func resumeAfterMicrophone() {
        isSuspendedForVoice = false
        guard shouldStayActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self = self, self.shouldStayActive, !self.isSuspendedForVoice else { return }
            self.startEngineInternal()
        }
    }

    /// Re-activates the silent keep-alive audio session if it was enabled and paused by mic/route/system changes.
    func ensureRunning() {
        guard shouldStayActive && !isSuspendedForVoice else { return }
        if engine?.isRunning == true && playerNode?.isPlaying == true {
            return
        }
        startEngineInternal()
    }

    private func startEngineInternal() {
        playerNode?.stop()
        engine?.stop()
        playerNode = nil
        engine = nil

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
                lastError = "Не удалось создать аудиобуфер"
                return
            }
            buffer.frameLength = 8000
            if let channelData = buffer.floatChannelData {
                // Ultra-low -96 dB sub-audible sine keeps CoreAudio active in background
                // without producing any audible sound or disturbing other audio apps.
                let samples = channelData[0]
                let amp: Float = 0.000015
                let step: Float = (2.0 * Float.pi * 20.0) / 8000.0
                for i in 0..<8000 {
                    samples[i] = sin(Float(i) * step) * amp
                }
            }

            audioEngine.connect(node, to: audioEngine.mainMixerNode, format: format)
            audioEngine.mainMixerNode.outputVolume = 0.05
            audioEngine.prepare()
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
        shouldStayActive = false
        playerNode?.stop()
        engine?.stop()
        playerNode = nil
        engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isActive = false
    }

    private func recoverIfNeeded() {
        guard shouldStayActive && !isSuspendedForVoice else { return }
        if engine?.isRunning != true || playerNode?.isPlaying != true {
            startEngineInternal()
        }
    }

    private func handleInterruption(_ notification: Notification) {
        guard shouldStayActive && !isSuspendedForVoice,
              let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }

        if type == .ended {
            startEngineInternal()
        }
    }
}
