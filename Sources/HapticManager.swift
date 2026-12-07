import Foundation
import UIKit
import CoreHaptics

final class HapticManager {
    static let shared = HapticManager()

    private var engine: CHHapticEngine?
    private let supportsHaptics: Bool
    private let rigidGen = UIImpactFeedbackGenerator(style: .rigid)
    private let lightGen = UIImpactFeedbackGenerator(style: .light)
    private let heavyGen = UIImpactFeedbackGenerator(style: .heavy)

    private init() {
        supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        if supportsHaptics {
            buildEngine()
        }
    }

    func prepare() {
        rigidGen.prepare()
        lightGen.prepare()
        heavyGen.prepare()
        try? engine?.start()
    }

    private func buildEngine() {
        do {
            let eng = try CHHapticEngine()
            eng.playsHapticsOnly = true
            eng.isAutoShutdownEnabled = true
            eng.resetHandler = { [weak self] in
                try? self?.engine?.start()
            }
            try eng.start()
            self.engine = eng
        } catch {
            self.engine = nil
        }
    }

    func rollerTick(major: Bool) {
        guard supportsHaptics, let engine = engine else {
            if major {
                rigidGen.impactOccurred(intensity: 0.95)
            } else {
                lightGen.impactOccurred(intensity: 0.60)
            }
            return
        }
        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: major ? 0.92 : 0.48)
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: major ? 0.96 : 0.88)
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: 0)
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            rigidGen.impactOccurred(intensity: major ? 0.9 : 0.5)
        }
    }

    func switchClack() {
        guard supportsHaptics, let engine = engine else {
            rigidGen.impactOccurred(intensity: 1.0)
            return
        }
        let e1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.85),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.98)
            ],
            relativeTime: 0
        )
        let e2 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.95),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.78)
            ],
            relativeTime: 0.024
        )
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: [e1, e2], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            rigidGen.impactOccurred()
        }
    }

    func shutterSnap() {
        guard supportsHaptics, let engine = engine else {
            heavyGen.impactOccurred()
            return
        }
        let e1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.92)
            ],
            relativeTime: 0
        )
        let e2 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.72),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.80)
            ],
            relativeTime: 0.036
        )
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: [e1, e2], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            heavyGen.impactOccurred()
        }
    }
}
