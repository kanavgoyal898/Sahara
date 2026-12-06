import Foundation
import Metal
import os

/// Generates GPU heat with duty-cycled Metal compute work.
///
/// Mirrors `LoadGenerator`: during `duty × period` it keeps the GPU busy with
/// short (~2 ms) compute batches, then idles for the rest of the period. Short
/// batches let the window server slip its own frames in between. A worker
/// thread stands down on its own if the controller's heartbeat goes stale, and
/// a GPU error stops it for good (see `hasFailed`). GPU die sensors count
/// toward the hottest-die reading, so the same emergency stops cover it.
public final class GPULoadGenerator: LoadSink, @unchecked Sendable {
    public let period: TimeInterval
    public let heartbeatTimeout: TimeInterval
    /// Target GPU time per batch.
    public static let batchSeconds = 0.002
    /// Threads per batch: enough to occupy every GPU core.
    static let gridSize = 1 << 16
    /// Most loop rounds per thread in one batch, so a batch can never run long
    /// enough to delay a pause or stop.
    static let maximumRounds: UInt32 = 1 << 16

    public let deviceName: String

    private struct State {
        var duty: Double = 0
        var running = false
        var lastHeartbeat: UInt64 = 0
        var completedBatches = 0
        var failed = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let group = DispatchGroup()
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLComputePipelineState
    private let output: any MTLBuffer

    static let shaderSource = """
        #include <metal_stdlib>
        using namespace metal;

        // Four independent chains of x = x * 0.9999 + 0.0001, which converges to 1.
        kernel void heat(device float4 *out [[buffer(0)]],
                         constant uint &rounds [[buffer(1)]],
                         uint id [[thread_position_in_grid]]) {
            float4 a = float4(0.50f, 0.51f, 0.52f, 0.53f) + float(id & 255) * 1e-4f;
            float4 b = a + 0.1f, c = a + 0.2f, d = a + 0.3f;
            const float4 m = float4(0.9999f), k = float4(0.0001f);
            for (uint i = 0; i < rounds; i++) {
                a = fma(a, m, k); b = fma(b, m, k); c = fma(c, m, k); d = fma(d, m, k);
            }
            out[id] = a + b + c + d;
        }
        """

    /// Returns `nil` if this Mac has no usable Metal GPU.
    public init?(
        period: TimeInterval = 0.1, heartbeatTimeout: TimeInterval = 3,
        device: (any MTLDevice)? = MTLCreateSystemDefaultDevice()
    ) {
        guard let device, let queue = device.makeCommandQueue(),
            let library = try? device.makeLibrary(source: Self.shaderSource, options: nil),
            let function = library.makeFunction(name: "heat"),
            let pipeline = try? device.makeComputePipelineState(function: function),
            let output = device.makeBuffer(
                length: Self.gridSize * MemoryLayout<SIMD4<Float>>.stride, options: .storageModePrivate)
        else { return nil }
        self.period = period
        self.heartbeatTimeout = heartbeatTimeout
        self.deviceName = device.name
        self.queue = queue
        self.pipeline = pipeline
        self.output = output
    }

    deinit { stop() }

    /// The default GPU's name if Sahara can heat with it (the device exists and
    /// the heat shader compiles), or `nil`.
    public static var usableDeviceName: String? {
        GPULoadGenerator()?.deviceName
    }

    /// Batches finished so far, for tests and diagnostics.
    public var completedBatches: Int { state.withLock { $0.completedBatches } }

    public var isRunning: Bool { state.withLock { $0.running } }

    /// `true` once a GPU error has stopped it for the rest of the session.
    public var hasFailed: Bool { state.withLock { $0.failed } }

    public func start() {
        let alreadyRunning = state.withLock { s -> Bool in
            if s.running { return true }
            s.running = true
            s.duty = 0
            s.lastHeartbeat = DispatchTime.now().uptimeNanoseconds
            return false
        }
        guard !alreadyRunning else { return }
        group.enter()
        let thread = Thread { [self] in
            defer { group.leave() }
            work()
        }
        thread.name = "sahara.gpu"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    public func setDuty(_ duty: Double) {
        let clamped = duty.isFinite ? min(max(duty, 0), 1) : 0
        state.withLock {
            $0.duty = clamped
            $0.lastHeartbeat = DispatchTime.now().uptimeNanoseconds
        }
    }

    public func stop() {
        state.withLock {
            $0.running = false
            $0.duty = 0
        }
        _ = group.wait(timeout: .now() + period * 5)
    }

    private func work() {
        let periodNanos = UInt64(period * 1_000_000_000)
        let timeoutNanos = UInt64(heartbeatTimeout * 1_000_000_000)
        var rounds: UInt32 = 256

        while true {
            let (duty, running, heartbeat) = state.withLock { ($0.duty, $0.running, $0.lastHeartbeat) }
            guard running else { break }

            let cycleStart = DispatchTime.now().uptimeNanoseconds
            if cycleStart &- heartbeat > timeoutNanos {
                // Watchdog: the controller stopped talking to us. Stand down.
                state.withLock {
                    $0.running = false; $0.duty = 0
                }
                break
            }

            let busyUntil = cycleStart + UInt64(Double(periodNanos) * duty)
            while DispatchTime.now().uptimeNanoseconds < busyUntil {
                guard let seconds = runBatch(rounds: rounds) else {
                    // The GPU reported an error: stop using it.
                    state.withLock {
                        $0.running = false; $0.duty = 0; $0.failed = true
                    }
                    return
                }
                state.withLock { $0.completedBatches += 1 }
                rounds = Self.nextRounds(rounds, measuredSeconds: seconds)
            }

            let elapsed = DispatchTime.now().uptimeNanoseconds &- cycleStart
            if elapsed < periodNanos {
                Thread.sleep(forTimeInterval: Double(periodNanos - elapsed) / 1_000_000_000)
            }
        }
    }

    /// Runs one batch and returns how long it took in seconds, or `nil` on error.
    /// Wall-clock time, which also covers submission and never reads as zero
    /// the way unreported GPU timestamps can.
    private func runBatch(rounds: UInt32) -> Double? {
        guard let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeComputeCommandEncoder() else {
            return nil
        }
        var rounds = rounds
        let start = DispatchTime.now().uptimeNanoseconds
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(output, offset: 0, index: 0)
        encoder.setBytes(&rounds, length: MemoryLayout<UInt32>.size, index: 1)
        let width = min(pipeline.maxTotalThreadsPerThreadgroup, 256)
        encoder.dispatchThreads(
            MTLSize(width: Self.gridSize, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
        encoder.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        guard buffer.status == .completed else { return nil }
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
    }

    /// Scales the work per batch toward `batchSeconds` of GPU time.
    static func nextRounds(_ rounds: UInt32, measuredSeconds: Double) -> UInt32 {
        guard measuredSeconds > 0 else { return min(rounds * 2, maximumRounds) }
        let scale = min(max(batchSeconds / measuredSeconds, 0.5), 2)
        return UInt32(min(max(Double(rounds) * scale, 16), Double(maximumRounds)))
    }
}
