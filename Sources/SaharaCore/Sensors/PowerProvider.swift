public protocol PowerProvider: Sendable {
    func status() -> PowerStatus
}
