import Foundation
import AVFoundation

final class TypewriterSoundPlayer {
    static let shared = TypewriterSoundPlayer()

    enum SoundEvent {
        case keystroke
        case spacebar
        case returnKey
        case backspace
    }

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var isEngineConfigured = false

    private var keystrokeBuffers: [AVAudioPCMBuffer] = []
    private var spacebarBuffers: [AVAudioPCMBuffer] = []
    private var returnBuffer: AVAudioPCMBuffer?
    private var backspaceBuffers: [AVAudioPCMBuffer] = []

    private init() {
        let sampleRate: Double = 44_100
        self.format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        pregenerateBuffers(sampleRate: sampleRate)
    }

    func play(_ event: SoundEvent) {
        guard ValentineTypographySettings.shared.isTypewriterSoundEnabled else { return }

        if !isEngineConfigured {
            configureEngine()
        }

        if !engine.isRunning {
            try? engine.start()
        }

        let selectedBuffer: AVAudioPCMBuffer?
        switch event {
        case .keystroke:
            selectedBuffer = keystrokeBuffers.randomElement()
        case .spacebar:
            selectedBuffer = spacebarBuffers.randomElement()
        case .returnKey:
            selectedBuffer = returnBuffer
        case .backspace:
            selectedBuffer = backspaceBuffers.randomElement()
        }

        guard let buffer = selectedBuffer else { return }
        if !playerNode.isPlaying {
            playerNode.play()
        }
        playerNode.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }

    private func configureEngine() {
        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.55
        isEngineConfigured = true
    }

    private func pregenerateBuffers(sampleRate: Double) {
        // 4 variantes de frappes de touches (barres à caractères Olivetti)
        for index in 0..<4 {
            let pitchShift = 0.94 + (Double(index) * 0.04)
            let gain = 0.34 + (Double(index % 2) * 0.04)
            if let buf = makeKeystrokeBuffer(sampleRate: sampleRate, pitchMultiplier: pitchShift, gain: gain) {
                keystrokeBuffers.append(buf)
            }
        }

        // 2 variantes pour la barre d'espace (plus grave et feutrée)
        for index in 0..<2 {
            let pitchShift = 0.96 + (Double(index) * 0.07)
            if let buf = makeSpacebarBuffer(sampleRate: sampleRate, pitchMultiplier: pitchShift) {
                spacebarBuffers.append(buf)
            }
        }

        // Retour chariot + clochette mécanique subtile
        returnBuffer = makeReturnBuffer(sampleRate: sampleRate)

        // 2 variantes pour la touche Effacer
        for index in 0..<2 {
            let pitchShift = 0.95 + (Double(index) * 0.08)
            if let buf = makeBackspaceBuffer(sampleRate: sampleRate, pitchMultiplier: pitchShift) {
                backspaceBuffers.append(buf)
            }
        }
    }

    // MARK: - Synthèse acoustique mécanique

    private func makeKeystrokeBuffer(sampleRate: Double, pitchMultiplier: Double, gain: Double) -> AVAudioPCMBuffer? {
        let duration = 0.042
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var seed: UInt64 = UInt64(pitchMultiplier * 10_000) &+ 12345
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            // Bruit blanc déterministe
            seed = seed &* 6364136223846793005 &+ 1
            let noise = (Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)) * 2.0 - 1.0

            // Impact du caractère sur le cylindre (transitoire court) + résonance du châssis
            let strikeEnv = exp(-t * 260.0)
            let bodyEnv = exp(-t * 95.0)
            let thud = sin(2.0 * .pi * 235.0 * pitchMultiplier * t) * 0.55
            let click = sin(2.0 * .pi * 1_650.0 * pitchMultiplier * t) * 0.35

            let sample = ((noise * 0.75 + click) * strikeEnv + thud * bodyEnv) * gain
            channel[i] = Float(max(-0.95, min(0.95, sample)))
        }
        return buffer
    }

    private func makeSpacebarBuffer(sampleRate: Double, pitchMultiplier: Double) -> AVAudioPCMBuffer? {
        let duration = 0.055
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var seed: UInt64 = UInt64(pitchMultiplier * 20_000) &+ 67890
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            seed = seed &* 6364136223846793005 &+ 1
            let noise = (Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)) * 2.0 - 1.0

            let env = exp(-t * 85.0)
            let lowThump = sin(2.0 * .pi * 145.0 * pitchMultiplier * t) * 0.85
            let sample = (lowThump + noise * 0.35 * exp(-t * 180.0)) * env * 0.38
            channel[i] = Float(max(-0.95, min(0.95, sample)))
        }
        return buffer
    }

    private func makeReturnBuffer(sampleRate: Double) -> AVAudioPCMBuffer? {
        let duration = 0.24
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var seed: UInt64 = 987654321
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            seed = seed &* 6364136223846793005 &+ 1
            let noise = (Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)) * 2.0 - 1.0

            // Glissement mécanique du chariot (0 -> 70 ms) + clochette douce à partir de 35 ms
            let carriageEnv = exp(-t * 48.0)
            let carriage = (noise * 0.45 + sin(2.0 * .pi * 310.0 * t) * 0.4) * carriageEnv * 0.32

            let bellT = max(0.0, t - 0.032)
            let bellGate = t >= 0.032 ? 1.0 : 0.0
            let bellEnv = exp(-bellT * 16.0) * bellGate
            let bell = (sin(2.0 * .pi * 2_093.0 * bellT) * 0.65 + sin(2.0 * .pi * 4_186.0 * bellT) * 0.20) * bellEnv * 0.16

            let sample = carriage + bell
            channel[i] = Float(max(-0.95, min(0.95, sample)))
        }
        return buffer
    }

    private func makeBackspaceBuffer(sampleRate: Double, pitchMultiplier: Double) -> AVAudioPCMBuffer? {
        let duration = 0.036
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frameCount

        var seed: UInt64 = UInt64(pitchMultiplier * 30_000) &+ 44556
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            seed = seed &* 6364136223846793005 &+ 1
            let noise = (Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)) * 2.0 - 1.0

            let env = exp(-t * 210.0)
            let ratchet = sin(2.0 * .pi * 520.0 * pitchMultiplier * t) * 0.55
            let sample = (ratchet + noise * 0.55) * env * 0.28
            channel[i] = Float(max(-0.95, min(0.95, sample)))
        }
        return buffer
    }
}
