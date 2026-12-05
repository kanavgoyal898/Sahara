/// Named warmth levels, expressed as CPU die temperature targets.
///
/// Apple Silicon idles around 40–60 °C and is designed to run up to ~100 °C,
/// so these sit comfortably inside the normal operating envelope.
public enum Preset: String, CaseIterable, Sendable {
    case cozy, warm, toasty

    public var targetCelsius: Double {
        switch self {
        case .cozy: 65
        case .warm: 72
        case .toasty: 80
        }
    }
}
