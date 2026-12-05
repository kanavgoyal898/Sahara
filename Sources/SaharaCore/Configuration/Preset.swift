/// Named warmth levels. Each maps to a target for every heat mode.
///
/// CPU targets sit comfortably inside Apple Silicon's normal envelope (it
/// idles around 40–60 °C and is designed to run up to ~100 °C). Chassis
/// targets are battery temperatures, kept well below the 40 °C safety stop.
public enum Preset: String, CaseIterable, Sendable {
    case cozy, warm, toasty

    public func target(for mode: HeatMode) -> Double {
        switch (self, mode) {
        case (.cozy, .chassis): 32
        case (.warm, .chassis): 34
        case (.toasty, .chassis): 36
        case (.cozy, .cpu): 65
        case (.warm, .cpu): 72
        case (.toasty, .cpu): 80
        }
    }

    /// The preset whose target for `mode` equals `target`, if any.
    public static func matching(_ target: Double, mode: HeatMode) -> Preset? {
        allCases.first { $0.target(for: mode) == target }
    }
}
