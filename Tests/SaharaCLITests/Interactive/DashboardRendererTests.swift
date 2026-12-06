import SaharaCore
import Testing

@testable import SaharaCLI

@Suite("Dashboard layout")
struct DashboardRendererTests {
    static func report(
        mode: HeatMode = .cpu, cpu: Double? = 71.4, duty: Double = 0.58, maxDuty: Double = 1,
        warning: String? = nil, fanRPM: Double = 0
    ) -> TickReport {
        TickReport(
            mode: mode, elapsed: 350, remaining: 1450, duration: 1800, target: mode == .chassis ? 34 : 72,
            aimCelsius: mode == .chassis ? 74.5 : nil,
            readings: Readings(
                cpuCelsius: cpu, batteryCelsius: 33.1, thermalLevel: .nominal, isLowPowerModeEnabled: false,
                power: PowerStatus(isOnAC: true, batteryPercent: 100),
                fans: FanStatus(fans: [FanReading(actual: fanRPM, minimum: 2317, maximum: 6800)])),
            duty: duty, maxDuty: maxDuty, isPaused: false, warning: warning)
    }

    static let states: [DashboardSnapshot] = [
        // Before the first tick.
        DashboardSnapshot(
            mode: .cpu, target: 65, isPaused: false, isStopping: false, hardware: "9 cores + GPU", report: nil,
            history: [],
            message: "Warming up..."),
        // Running with a full history.
        DashboardSnapshot(
            mode: .cpu, target: 72, isPaused: false, isStopping: false, hardware: "9 cores + GPU", report: report(),
            history: (0..<200).map { 60 + Double($0 % 13) }, message: nil),
        // Paused, custom target, short history.
        DashboardSnapshot(
            mode: .cpu, target: 73, isPaused: true, isStopping: false, hardware: "1 cores + GPU",
            report: report(duty: 0),
            history: [60, 61, 62], message: "Paused. Press p to resume."),
        // Stopping with a long warning and no CPU sensor.
        DashboardSnapshot(
            mode: .cpu, target: 85, isPaused: false, isStopping: true, hardware: "12 cores + GPU",
            report: report(
                cpu: nil, duty: 1, maxDuty: 0.4,
                warning: String(repeating: "no CPU temperature, limited to 40% ", count: 5)),
            history: [], message: nil),
        // Chassis mode, running, busy fans.
        DashboardSnapshot(
            mode: .chassis, target: 34, isPaused: false, isStopping: false, hardware: "9 cores + GPU",
            report: report(mode: .chassis, warning: "fans are up, easing off so heat stays in the case", fanRPM: 4400),
            history: (0..<200).map { 30 + Double($0) / 100 }, message: nil),
        // Chassis mode, before the first tick, custom target.
        DashboardSnapshot(
            mode: .chassis, target: 35, isPaused: false, isStopping: true, hardware: "1 cores + GPU", report: nil,
            history: [],
            message: nil),
    ]

    @Test(arguments: [44, 60, 80, 120, 200], [false, true])
    func everyBoxLineHasTheSameWidth(columns: Int, colours: Bool) {
        let terminal = Terminal(isInteractive: colours)
        let boxWidth = min(columns, DashboardRenderer.maximumBoxWidth)
        // Boxes narrower than the terminal are centred.
        let expected = (columns - boxWidth) / 2 + boxWidth
        for state in Self.states {
            let lines = DashboardRenderer.render(
                state, size: TerminalSize(columns: columns, rows: 40), terminal: terminal)
            let box = lines.dropLast()  // The key hints sit below the box.
            for line in box {
                #expect(TextLayout.width(line) == expected, "\(TextLayout.width(line)) != \(expected): \(line)")
            }
            #expect(TextLayout.width(lines.last ?? "") <= expected)
            #expect(box.first?.contains("╭") == true && box.last?.contains("╰") == true)
        }
    }

    @Test(arguments: [6, 10, 30, 43])
    func narrowTerminalsGetCompactLinesThatFit(columns: Int) {
        for state in Self.states {
            let lines = DashboardRenderer.render(
                state, size: TerminalSize(columns: columns, rows: 40), terminal: Terminal(isInteractive: true))
            #expect(lines.allSatisfy { TextLayout.width($0) <= columns })
            #expect(lines.last?.contains("quit") == true)  // Key hints are never cut off.
            #expect(!lines.joined().contains("╭"))
        }
    }

    @Test(arguments: [30, 60, 80, 120, 200])
    func neverDrawsMoreLinesThanTheTerminalHasAndAlwaysShowsHowToQuit(columns: Int) {
        for state in Self.states {
            for rows in 1...60 {
                let lines = DashboardRenderer.render(
                    state, size: TerminalSize(columns: columns, rows: rows), terminal: Terminal(isInteractive: true))
                #expect(lines.count <= rows, "\(lines.count) lines in \(rows) rows")
                #expect(lines.last?.contains("q") == true)
                #expect(lines.allSatisfy { TextLayout.width($0) <= columns })
            }
        }
    }

    @Test func shortTerminalsKeepTheBoxIntactByDroppingDetail() {
        let lines = DashboardRenderer.render(
            Self.states[4], size: TerminalSize(columns: 80, rows: 10), terminal: Terminal(isInteractive: false))
        #expect(lines.count <= 10)
        #expect(lines.first?.contains("╭") == true)
        #expect(lines[lines.count - 2].contains("╰"))
        #expect(lines.last?.contains("quit") == true)
        // The essentials survive; spacers and secondary rows go first.
        #expect(lines.contains { $0.contains("Chassis") })
        #expect(lines.contains { $0.contains("Effort") })
        #expect(lines.contains { $0.contains("Time left") })
        #expect(!lines.contains { $0.contains("Thermal") })
    }

    @Test func tallTerminalsGetATallerGraph() {
        let terminal = Terminal(isInteractive: false)
        func graphRows(_ rows: Int) -> Int {
            let lines = DashboardRenderer.render(
                Self.states[1], size: TerminalSize(columns: 80, rows: rows), terminal: terminal)
            // Graph rows hold block characters and sit between History and the caption.
            return lines.filter { $0.contains { Sparkline.levels.contains($0) } && !$0.contains("Effort") }.count
        }
        #expect(graphRows(24) > 1)
        #expect(graphRows(60) == DashboardRenderer.maximumGraphHeight)
        #expect(graphRows(14) <= 1)
    }

    @Test func wideTerminalsCentreTheBox() {
        let lines = DashboardRenderer.render(
            Self.states[1], size: TerminalSize(columns: 200, rows: 40), terminal: Terminal(isInteractive: false))
        let margin = (200 - DashboardRenderer.maximumBoxWidth) / 2
        #expect(lines[0].hasPrefix(String(repeating: " ", count: margin) + "╭"))
    }

    @Test func showsStateAndLabelInTheTitleBar() {
        let terminal = Terminal(isInteractive: false)
        let size = TerminalSize(columns: 80, rows: 40)
        #expect(
            DashboardRenderer.render(Self.states[1], size: size, terminal: terminal)[0].hasSuffix("warm · running ─╮"))
        #expect(
            DashboardRenderer.render(Self.states[2], size: size, terminal: terminal)[0].hasSuffix("custom · paused ─╮"))
    }

    @Test func plainOutputNeverContainsEscapeCodes() {
        for state in Self.states {
            for columns in [30, 50, 80] {
                let lines = DashboardRenderer.render(
                    state, size: TerminalSize(columns: columns, rows: 40), terminal: Terminal(isInteractive: false))
                #expect(!lines.joined().contains("\u{1B}"))
            }
        }
    }

    @Test func longNotesAreCutWithAnEllipsis() {
        let lines = DashboardRenderer.render(
            Self.states[3], size: TerminalSize(columns: 50, rows: 40), terminal: Terminal(isInteractive: false))
        #expect(lines.contains { $0.contains("…") })
    }

    @Test func pausedEffortGaugeIsEmpty() {
        let lines = DashboardRenderer.render(
            Self.states[2], size: TerminalSize(columns: 80, rows: 40), terminal: Terminal(isInteractive: false))
        let effort = lines.first { $0.contains("Effort") } ?? ""
        #expect(!effort.contains("█"))
        #expect(effort.contains("0%"))
    }
}
