/// Splits one effort level between the GPU and the CPU, GPU first.
///
/// The GPU only reaches full power when it runs without gaps: duty-cycled at
/// partial effort it clocks down and drew about 2 W on an M3 Pro, against
/// 18–22 W flat out. So the first `gpuShare` of effort brings the GPU up to
/// full, and the rest goes to the CPU, whose duty cycling costs nothing. When
/// the controller eases off (near target, or because the fans are up), the CPU
/// gives way first and the GPU keeps running at full power. If the GPU fails,
/// the CPU takes the whole range.
public final class SplitLoad: LoadSink, @unchecked Sendable {
    public let cpu: any LoadSink
    public let gpu: any LoadSink
    /// Share of the effort range that drives the GPU, in `0...1`.
    public let gpuShare: Double

    /// The GPU's share by default: its ~22 W against ~35 W for every CPU core
    /// at full effort on an M3 Pro.
    public static let defaultGPUShare = 0.4

    public init(cpu: any LoadSink, gpu: any LoadSink, gpuShare: Double = SplitLoad.defaultGPUShare) {
        self.cpu = cpu
        self.gpu = gpu
        self.gpuShare = min(max(gpuShare, 0), 1)
    }

    /// The (CPU, GPU) duties for an overall effort.
    public static func duties(for effort: Double, gpuShare: Double) -> (cpu: Double, gpu: Double) {
        let effort = min(max(effort, 0), 1)
        guard gpuShare > 0 else { return (effort, 0) }
        guard gpuShare < 1 else { return (0, effort) }
        let gpu = min(effort / gpuShare, 1)
        let cpu = max((effort - gpuShare) / (1 - gpuShare), 0)
        return (cpu, gpu)
    }

    public func start() {
        cpu.start()
        gpu.start()
    }

    /// Refreshes both watchdogs on every call, even when a part gets zero.
    public func setDuty(_ duty: Double) {
        let (cpuDuty, gpuDuty) = Self.duties(for: duty, gpuShare: gpu.hasFailed ? 0 : gpuShare)
        cpu.setDuty(cpuDuty)
        gpu.setDuty(gpuDuty)
    }

    /// A GPU that failed for good doesn't count: the CPU carries on without it.
    public var isRunning: Bool { cpu.isRunning && (gpu.isRunning || gpu.hasFailed) }

    public func stop() {
        cpu.stop()
        gpu.stop()
    }
}
