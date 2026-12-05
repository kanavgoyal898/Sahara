import Foundation

/// macOS's own assessment of thermal pressure (mirrors `ProcessInfo.ThermalState`).
public enum ThermalLevel: Int, Sendable, Comparable, CustomStringConvertible {
    case nominal, fair, serious, critical

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var description: String {
        switch self {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        }
    }

    init(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .critical  // Unknown future states: assume the worst.
        }
    }
}

/// OS-level signals that are independent of the raw sensors.
public protocol SystemStateProvider: Sendable {
    var thermalLevel: ThermalLevel { get }
    var isLowPowerModeEnabled: Bool { get }
}

public struct ProcessInfoSystemState: SystemStateProvider {
    public init() {}

    public var thermalLevel: ThermalLevel { ThermalLevel(ProcessInfo.processInfo.thermalState) }
    public var isLowPowerModeEnabled: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }
}
