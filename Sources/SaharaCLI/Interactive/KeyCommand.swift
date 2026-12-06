import SaharaCore

/// What a key press means while a session is running.
enum KeyCommand: Equatable {
    case adjustTarget(by: Double)
    case selectPreset(Preset)
    case togglePause
    case quit

    init?(_ key: Key) {
        switch key {
        case .up, .right, .character("+"), .character("="), .character("k"):
            self = .adjustTarget(by: 1)
        case .down, .left, .character("-"), .character("_"), .character("j"):
            self = .adjustTarget(by: -1)
        case .character("1"):
            self = .selectPreset(.cozy)
        case .character("2"):
            self = .selectPreset(.warm)
        case .character("3"):
            self = .selectPreset(.toasty)
        case .character("p"), .character("P"), .character(" "):
            self = .togglePause
        case .character("q"), .character("Q"), .escape, .interrupt:
            self = .quit
        default:
            return nil
        }
    }

    /// Applies the command and returns a short message describing the result.
    func apply(to control: SessionControl) -> String {
        switch self {
        case .adjustTarget(let delta):
            let target = control.adjustTarget(by: delta)
            return "Target \(Format.celsius(target))"
        case .selectPreset(let preset):
            let target = control.setTarget(preset.target(for: control.mode))
            return "\(preset.rawValue.capitalized): target \(Format.celsius(target))"
        case .togglePause:
            return control.togglePause() ? "Paused. Press p to resume." : "Resumed."
        case .quit:
            control.requestStop()
            return "Stopping..."
        }
    }
}
