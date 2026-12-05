/// Renders a series of values as a one-line bar chart.
enum Sparkline {
    static let levels: [Character] = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]

    /// - Parameters:
    ///   - values: Oldest first. Only the newest `width` values are drawn.
    ///   - width: Number of columns; shorter series are left-padded with spaces.
    ///   - minimumSpan: Smallest vertical range, so sensor noise doesn't look dramatic.
    static func render(_ values: [Double], width: Int, minimumSpan: Double = 5) -> String {
        guard width > 0 else { return "" }
        let recent = Array(values.suffix(width))
        let padding = String(repeating: " ", count: width - recent.count)
        guard let low = recent.min(), let high = recent.max() else { return padding }

        let center = (low + high) / 2
        let span = max(high - low, minimumSpan)
        let bottom = center - span / 2
        let top = levels.count - 1

        let bars = recent.map { value -> Character in
            let fraction = (value - bottom) / span
            let index = Int((fraction * Double(top)).rounded())
            return levels[min(max(index, 0), top)]
        }
        return padding + String(bars)
    }
}
