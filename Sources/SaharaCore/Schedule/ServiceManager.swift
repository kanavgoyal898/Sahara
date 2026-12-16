import Foundation

/// Loads and unloads launchd jobs. Abstracted so tests don't touch launchd.
public protocol ServiceManager: Sendable {
    func load(plistAt url: URL) throws(ScheduleError)
    /// Unloads `label` if it's loaded, and waits for it to go; does nothing otherwise.
    func unload(label: String)
}
