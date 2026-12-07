import SaharaCore

/// Everything the dashboard shows, captured at one moment.
struct DashboardSnapshot {
    var mode: HeatMode
    /// Target for `mode`: chassis (battery) or CPU temperature.
    var target: Double
    var isPaused: Bool
    var isStopping: Bool
    /// What's heating, such as "11 cores + GPU".
    var hardware: String
    var report: TickReport?
    /// Temperatures of what `mode` steers by, oldest first, one per tick.
    var history: [Double]
    var message: String?
}

/// Lays out the dashboard as lines of text. Pure, so layout can be tested.
///
/// The layout responds to the terminal's size:
/// - Width: at least `minimumBoxWidth` columns gets a bordered box whose every
///   line is the same visible width, up to `maximumBoxWidth`, centred beyond
///   that. Narrower terminals get unbordered lines truncated to fit.
/// - Height: spare rows make the history graph taller (up to
///   `maximumGraphHeight`). When rows are short, the least important lines go
///   first; the borders and key hints always stay. Never returns more lines
///   than the terminal has rows.
enum DashboardRenderer {
    static let minimumBoxWidth = 44
    static let maximumBoxWidth = 120
    static let maximumGraphHeight = 8
    static let leftLabelWidth = 11
    static let rightLabelWidth = 9

    static func render(_ snapshot: DashboardSnapshot, size: TerminalSize, terminal: Terminal) -> [String] {
        let builder = Builder(snapshot: snapshot, terminal: terminal)
        let rows = max(size.rows, 1)
        if size.columns >= minimumBoxWidth {
            let width = min(size.columns, maximumBoxWidth)
            if let box = builder.boxed(width: width, rows: rows) {
                let margin = String(repeating: " ", count: (size.columns - width) / 2)
                return box.map { margin + $0 }
            }
        }
        return builder.compact(width: max(size.columns, 1), rows: rows)
    }

    // MARK: - Builder

    private struct Builder {
        /// A line of the layout. When rows run short, the highest `dropOrder`
        /// goes first (bottom-most first among equals); 0 is never dropped.
        struct Line {
            let text: String
            let dropOrder: Int

            init(_ text: String, dropOrder: Int = 0) {
                self.text = text
                self.dropOrder = dropOrder
            }
        }

        let snapshot: DashboardSnapshot
        let terminal: Terminal

        private func dim(_ text: String) -> String { terminal.paint(text, 2) }
        private func bold(_ text: String) -> String { terminal.paint(text, 1) }

        /// Drops lines until `lines` fits in `rows`, or returns `nil` if even the
        /// essential lines don't fit.
        private func fit(_ lines: [Line], into rows: Int) -> [Line]? {
            var lines = lines
            while lines.count > rows {
                guard let worst = lines.map(\.dropOrder).max(), worst > 0,
                    let index = lines.lastIndex(where: { $0.dropOrder == worst })
                else { return nil }
                lines.remove(at: index)
            }
            return lines
        }

        // MARK: Boxed layout

        /// The bordered layout, or `nil` if the terminal is too short for it.
        func boxed(width: Int, rows: Int) -> [String]? {
            let inner = width - 4  // "│ " + content + " │"
            let chrome = 3  // Top border, bottom border, key hints.
            var body = boxBody(inner, graphHeight: 1)
            let spare = rows - chrome - body.count
            if spare > 0 {
                body = boxBody(inner, graphHeight: min(1 + spare, DashboardRenderer.maximumGraphHeight))
            }
            guard let fitted = fit(body, into: rows - chrome) else { return nil }

            var lines = [topBorder(width)]
            lines += fitted.map { dim("│") + " " + TextLayout.padRight($0.text, to: inner) + " " + dim("│") }
            lines.append(dim("╰" + String(repeating: "─", count: width - 2) + "╯"))
            lines.append(footer(width))
            return lines
        }

        private func boxBody(_ inner: Int, graphHeight: Int) -> [Line] {
            let spacer = Line("", dropOrder: 4)
            let targetText = bold(Format.celsius(snapshot.target))
            var body = [spacer]
            switch snapshot.mode {
            case .chassis: body.append(Line(twoColumns(inner, "Chassis", chassisText, "Target", targetText)))
            case .cpu: body.append(Line(twoColumns(inner, "CPU", cpuText, "Target", targetText)))
            }
            body += historyRows(inner, height: graphHeight)
            body.append(spacer)
            body.append(Line(effortRow(inner)))
            body.append(spacer)
            switch snapshot.mode {
            case .chassis:
                body.append(Line(twoColumns(inner, "CPU", cpuText, "CPU aim", aimText), dropOrder: 2))
            case .cpu:
                body.append(Line(twoColumns(inner, "Battery", chassisText, "", ""), dropOrder: 2))
            }
            body.append(Line(twoColumns(inner, "Fans", fansText, "Power", powerText), dropOrder: 1))
            body.append(
                Line(twoColumns(inner, "Thermal", thermalText, "Heating", snapshot.hardware), dropOrder: 2))
            body.append(Line(twoColumns(inner, "Time left", timeLeftText, "Session", sessionText)))
            body.append(spacer)
            let note = noteText
            body.append(Line(TextLayout.truncate(note, to: inner, ellipsis: "…"), dropOrder: note.isEmpty ? 4 : 1))
            return body
        }

        private func topBorder(_ width: Int) -> String {
            let left = dim("╭─ ") + bold("Sahara") + " "
            // Drop detail from the left of the title until it fits.
            let candidates = [
                [snapshot.mode.rawValue, label, stateText], [label, stateText], [stateText],
            ]
            var right = ""
            var fill = 1
            for parts in candidates {
                right = " " + parts.joined(separator: dim(" · ")) + dim(" ─╮")
                fill = width - TextLayout.width(left) - TextLayout.width(right)
                if fill >= 1 { break }
            }
            fill = max(fill, 1)
            return left + dim(String(repeating: "─", count: fill)) + right
        }

        private func twoColumns(_ inner: Int, _ l1: String, _ v1: String, _ l2: String, _ v2: String) -> String {
            let half = inner / 2
            let left = TextLayout.padRight(dim(TextLayout.padRight(l1, to: leftLabelWidth)) + v1, to: half)
            let right = dim(TextLayout.padRight(l2, to: rightLabelWidth)) + v2
            return left + right
        }

        /// The history graph, `height` rows tall, plus a caption line.
        private func historyRows(_ inner: Int, height: Int) -> [Line] {
            let indent = leftLabelWidth
            let graphWidth = inner - indent
            let recent = Array(snapshot.history.suffix(graphWidth))
            // The chassis moves by a degree or two; don't let noise look dramatic.
            let span = snapshot.mode == .chassis ? 2.0 : 5.0
            let graph = Sparkline.rows(recent, width: graphWidth, height: height, minimumSpan: span)
            let colour = recent.last.map { targetColour($0) } ?? 2
            var lines = graph.enumerated().map { index, row in
                let label = index == 0 ? "History" : ""
                return Line(dim(TextLayout.padRight(label, to: indent)) + terminal.paint(row, colour))
            }

            guard let low = recent.min(), let high = recent.max() else {
                lines.append(Line("", dropOrder: 3))
                return lines
            }
            let caption = "last \(recent.count) s"
            let range = "\(Format.celsius(low)) – \(Format.celsius(high))"
            let gap = max(graphWidth - caption.count - range.count, 1)
            let text = String(repeating: " ", count: indent) + dim(caption + String(repeating: " ", count: gap) + range)
            lines.append(Line(text, dropOrder: 3))
            return lines
        }

        private func effortRow(_ inner: Int) -> String {
            let duty = snapshot.isPaused ? 0 : (snapshot.report?.duty ?? 0)
            let percent = TextLayout.padLeft("\(Int((duty * 100).rounded()))%", to: 5)
            let gaugeWidth = inner - leftLabelWidth - TextLayout.width(percent)
            let filled = Int((min(max(duty, 0), 1) * Double(gaugeWidth)).rounded())
            let bar = String(repeating: "█", count: filled)
            let rest = String(repeating: "░", count: gaugeWidth - filled)
            let barColour = snapshot.isPaused ? 2 : 33
            return dim(TextLayout.padRight("Effort", to: leftLabelWidth)) + terminal.paint(bar, barColour) + dim(rest)
                + percent
        }

        // MARK: Compact layout

        /// Unbordered lines for narrow or short terminals. Always fits: the key
        /// hints stay on the last line however few rows there are.
        func compact(width: Int, rows: Int) -> [String] {
            let effort = "\(Int(((snapshot.isPaused ? 0 : snapshot.report?.duty ?? 0) * 100).rounded()))%"
            let primary: (String, String) = snapshot.mode == .chassis ? ("Chassis", chassisText) : ("CPU", cpuText)
            let secondary: (String, String) = snapshot.mode == .chassis ? ("CPU", cpuText) : ("Battery", chassisText)
            func row(_ label: String, _ value: String, dropOrder: Int = 0) -> Line {
                Line(dim(TextLayout.padRight(label, to: 8)) + value, dropOrder: dropOrder)
            }
            let note = noteText
            var lines = [
                Line(bold("Sahara") + " " + snapshot.mode.rawValue + " " + label + " " + stateText),
                Line("", dropOrder: 4),
                row(primary.0, primary.1),
                row("Target", Format.celsius(snapshot.target), dropOrder: 1),
                row("Effort", effort, dropOrder: 1),
                row(secondary.0, secondary.1, dropOrder: 2),
                row("Fans", fansText, dropOrder: 2),
                row("Thermal", thermalText, dropOrder: 2),
                row("Left", timeLeftText),
                Line(TextLayout.truncate(note, to: width, ellipsis: "…"), dropOrder: note.isEmpty ? 4 : 1),
            ]
            // Leave the last row for the key hints.
            let room = max(rows - 1, 0)
            lines = fit(lines, into: room) ?? Array(lines.prefix(room))
            lines.append(Line(dim(compactHints(width))))
            return lines.map { TextLayout.truncate($0.text, to: width) }
        }

        /// Key hints for narrow terminals; the way to quit is always shown.
        private func compactHints(_ width: Int) -> String {
            let tiers = ["↑↓ target  1-3 preset  p pause  q quit", "↑↓  1-3  p pause  q quit", "q quit"]
            return tiers.first { $0.count <= width } ?? "q"
        }

        // MARK: Shared pieces

        private var label: String { Dashboard.label(forTarget: snapshot.target, mode: snapshot.mode) }

        private var stateText: String {
            if snapshot.isStopping { return dim("stopping") }
            if snapshot.isPaused { return terminal.paint("paused", 33) }
            return terminal.paint("running", 32)
        }

        private var cpuText: String {
            guard let cpu = snapshot.report?.readings.cpuCelsius else { return dim("--") }
            // In cpu mode the CPU is what's being steered, so colour it against the target.
            return snapshot.mode == .cpu ? terminal.paint(Format.celsius(cpu), targetColour(cpu)) : Format.celsius(cpu)
        }

        /// Battery temperature: the chassis reading.
        private var chassisText: String {
            guard let chassis = snapshot.report?.readings.batteryCelsius else { return dim("--") }
            return snapshot.mode == .chassis
                ? terminal.paint(Format.celsius(chassis), targetColour(chassis)) : Format.celsius(chassis)
        }

        private var aimText: String {
            guard let report = snapshot.report else { return dim("--") }
            return Format.celsius(report.aimCelsius)
        }

        private var fansText: String {
            guard let fans = snapshot.report?.readings.fans else { return dim("--") }
            guard let rpm = fans.fastestRPM else { return dim("none") }
            guard rpm > 0 else { return terminal.paint("off", 32) }
            let text = "\(Int(rpm.rounded())) rpm"
            let busy = ChassisController().fansAreLimiting(fans.load)
            return busy ? terminal.paint(text, 33) : text
        }

        private var powerText: String {
            guard let power = snapshot.report?.readings.power else { return dim("--") }
            let source = power.isOnAC ? "AC" : "Battery"
            return power.batteryPercent.map { "\(source) \($0)%" } ?? source
        }

        private var thermalText: String {
            guard let level = snapshot.report?.readings.thermalLevel else { return dim("--") }
            switch level {
            case .nominal: return terminal.paint("nominal", 32)
            case .fair: return terminal.paint("fair", 33)
            case .serious, .critical: return terminal.paint(level.description, 31)
            }
        }

        private var timeLeftText: String {
            guard let report = snapshot.report else { return dim("--") }
            return bold(Format.clock(report.remaining))
        }

        private var sessionText: String {
            guard let report = snapshot.report else { return dim("--") }
            return Format.clock(report.duration)
        }

        private var noteText: String {
            if let warning = snapshot.report?.warning {
                return terminal.paint("Note: " + warning, 33)
            }
            if let message = snapshot.message {
                return terminal.paint(message, 36)
            }
            return ""
        }

        private func footer(_ width: Int) -> String {
            let full: [(String, String)] = [
                ("↑↓", "target"), ("1", "cozy"), ("2", "warm"), ("3", "toasty"), ("p", "pause"), ("q", "quit"),
            ]
            let compact: [(String, String)] = [("↑↓", "target"), ("1-3", "preset"), ("p", "pause"), ("q", "quit")]
            func join(_ keys: [(String, String)]) -> String {
                "  " + keys.map { bold($0.0) + " " + dim($0.1) }.joined(separator: "   ")
            }
            let line = join(full)
            return TextLayout.width(line) <= width ? line : TextLayout.truncate(join(compact), to: width)
        }

        /// Cyan while well below target, yellow near it, red above it. The chassis
        /// moves slowly, so its bands are narrower.
        private func targetColour(_ celsius: Double) -> Int {
            let (below, above) = snapshot.mode == .chassis ? (2.0, 0.5) : (5.0, 2.0)
            return celsius < snapshot.target - below ? 36 : (celsius <= snapshot.target + above ? 33 : 31)
        }
    }
}
