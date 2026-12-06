import Foundation

/// Calls `onResize` whenever the terminal window changes size (SIGWINCH), so
/// the dashboard can redraw at once instead of on the next tick.
final class ResizeMonitor: @unchecked Sendable {
    private let source: any DispatchSourceSignal

    init(onResize: @escaping @Sendable () -> Void) {
        signal(SIGWINCH, SIG_IGN)
        source = DispatchSource.makeSignalSource(signal: SIGWINCH, queue: .global())
        source.setEventHandler(handler: onResize)
        source.resume()
    }

    deinit {
        source.cancel()
        signal(SIGWINCH, SIG_DFL)
    }
}
