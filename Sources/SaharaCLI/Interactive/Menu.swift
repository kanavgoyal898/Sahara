/// Inline, arrow-key driven prompts. Callers must enable `RawTerminal` first.
struct Menu {
    struct Option {
        let title: String
        let detail: String
    }

    let terminal: Terminal

    /// Lets the user pick one option with arrows/numbers and Enter.
    /// Returns `nil` if they cancel with q, Esc or Ctrl-C.
    func choose(_ question: String, options: [Option], initial: Int = 0) -> Int? {
        var selected = min(max(initial, 0), options.count - 1)
        var drawn = 0

        func draw() {
            var lines = [terminal.paint(question, 1)]
            for (index, option) in options.enumerated() {
                let isSelected = index == selected
                let marker = isSelected ? terminal.paint(">", 36) : " "
                let title = option.title.padding(toLength: 10, withPad: " ", startingAt: 0)
                let text = "\(marker) \(index + 1). \(isSelected ? terminal.paint(title, 1) : title)"
                lines.append(text + terminal.paint(option.detail, 2))
            }
            lines.append(terminal.paint("  ↑/↓ move   enter select   q cancel", 2))
            Screen.write(Screen.cursorUp(drawn) + "\r" + lines.map { $0 + Screen.clearToEndOfLine + "\n" }.joined())
            drawn = lines.count
        }

        draw()
        while true {
            guard let keys = RawTerminal.readKeys() else {
                Screen.write("\n")
                return nil  // Input closed: treat as cancel.
            }
            for key in keys {
                switch key {
                case .up, .left, .character("k"):
                    selected = (selected - 1 + options.count) % options.count
                case .down, .right, .character("j"):
                    selected = (selected + 1) % options.count
                case .character(let c) where c.wholeNumberValue.map({ (1...options.count).contains($0) }) == true:
                    selected = (c.wholeNumberValue ?? 1) - 1
                    draw()
                    return selected
                case .enter:
                    return selected
                case .escape, .interrupt, .character("q"):
                    return nil
                default:
                    continue
                }
            }
            draw()
        }
    }

    /// Lets the user dial in a number with the arrow keys.
    /// Returns `nil` if they cancel.
    func number(
        _ question: String, initial: Double, range: ClosedRange<Double>, step: Double = 1,
        format: (Double) -> String
    ) -> Double? {
        var value = min(max(initial, range.lowerBound), range.upperBound)

        func draw() {
            let text =
                "\(terminal.paint(question, 1))  < \(terminal.paint(format(value), 36)) >  "
                + terminal.paint("↑/↓ adjust   enter confirm   q cancel", 2)
            Screen.write("\r" + text + Screen.clearToEndOfLine)
        }

        draw()
        while true {
            guard let keys = RawTerminal.readKeys() else {
                Screen.write("\n")
                return nil  // Input closed: treat as cancel.
            }
            for key in keys {
                switch key {
                case .up, .right, .character("+"), .character("="):
                    value = min(value + step, range.upperBound)
                case .down, .left, .character("-"):
                    value = max(value - step, range.lowerBound)
                case .enter:
                    Screen.write("\n")
                    return value
                case .escape, .interrupt, .character("q"):
                    Screen.write("\n")
                    return nil
                default:
                    continue
                }
            }
            draw()
        }
    }
}
