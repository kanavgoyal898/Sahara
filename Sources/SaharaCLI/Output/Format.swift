import Foundation
import SaharaCore

enum Format {
    static func celsius(_ value: Double) -> String {
        String(format: "%.1f °C", value)
    }

    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let (h, m, s) = (total / 3600, (total % 3600) / 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    /// Right-aligns an integer in a field of `width` characters.
    static func padded(_ value: Int, width: Int) -> String {
        let text = String(value)
        return String(repeating: " ", count: max(0, width - text.count)) + text
    }

    static func cores(_ count: Int) -> String {
        count == 1 ? "1 core" : "\(count) cores"
    }

    static func power(_ power: PowerStatus) -> String {
        let source = power.isOnAC ? "AC adapter" : "battery"
        guard let percent = power.batteryPercent else { return source }
        return "\(source), \(percent)% charged"
    }

    static func summary(_ summary: SessionSummary) -> String {
        let headline: String
        switch summary.outcome {
        case .completed: headline = "Done. Enjoy the warmth."
        case .interrupted: headline = "Stopped. Stay warm!"
        case .aborted(let reason): headline = "Stopped for safety: \(reason)"
        }
        var lines = [headline]
        var detail = "   Ran \(clock(summary.elapsed)), average effort \(Int((summary.averageDuty * 100).rounded()))%"
        if summary.mode == .chassis, let start = summary.startChassisCelsius, let end = summary.endChassisCelsius {
            detail += "; chassis \(celsius(start)) → \(celsius(end))"
            if let peak = summary.peakCelsius { detail += ", CPU peak \(celsius(peak))" }
        } else if let start = summary.startCelsius, let end = summary.endCelsius, let peak = summary.peakCelsius {
            detail += "; CPU \(celsius(start)) → \(celsius(end)) (peak \(celsius(peak)))"
        }
        lines.append(detail + ".")
        return lines.joined(separator: "\n")
    }
}
