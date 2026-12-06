/// Renders a series of values as a bar chart one or more rows tall.
enum Sparkline {
    static let levels: [Character] = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]

    /// A one-row chart.
    ///
    /// - Parameters:
    ///   - values: Oldest first. Only the newest `width` values are drawn.
    ///   - width: Number of columns; shorter series are left-padded with spaces.
    ///   - minimumSpan: Smallest vertical range, so sensor noise doesn't look dramatic.
    static func render(_ values: [Double], width: Int, minimumSpan: Double = 5) -> String {
        rows(values, width: width, height: 1, minimumSpan: minimumSpan).first ?? ""
    }

    /// A chart `height` rows tall, top row first. Every row is `width` columns.
    ///
    /// Each row adds eight levels of resolution. The lowest value always shows
    /// at least a sliver, so the chart never looks empty.
    static func rows(_ values: [Double], width: Int, height: Int, minimumSpan: Double = 5) -> [String] {
        guard height > 0 else { return [] }
        guard width > 0 else { return Array(repeating: "", count: height) }
        let recent = Array(values.suffix(width))
        let padding = String(repeating: " ", count: width - recent.count)
        guard let low = recent.min(), let high = recent.max() else {
            return Array(repeating: padding, count: height)
        }

        let center = (low + high) / 2
        let span = max(high - low, minimumSpan)
        let bottom = center - span / 2
        let steps = levels.count
        let total = height * steps

        // How many eighths of a cell each column fills, from 1 to `total`.
        let filled = recent.map { value -> Int in
            let fraction = (value - bottom) / span
            return min(max(1 + Int((fraction * Double(total - 1)).rounded()), 1), total)
        }
        return (0..<height).reversed().map { row in
            padding
                + String(
                    filled.map { eighths -> Character in
                        let cell = min(max(eighths - row * steps, 0), steps)
                        return cell == 0 ? " " : levels[cell - 1]
                    })
        }
    }
}
