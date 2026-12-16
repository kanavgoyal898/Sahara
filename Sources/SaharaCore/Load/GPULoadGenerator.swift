import Foundation
import Metal
import MetalPerformanceShaders
import os

/// Generates GPU heat with duty-cycled matrix multiplication.
///
/// Mirrors `LoadGenerator`: during `duty × period` it keeps the GPU busy, then
/// idles for the rest of the period. The work is single-precision matrix
/// multiplication through Metal Performance Shaders on random inputs. On an
/// M3 Pro, half precision drew 22.7 W against 13.3 W for a plain multiply-add
/// shader; single precision on random inputs drew about 4% more again (25.3 W
/// against 24.4 W in alternating runs), since every operand bit keeps
/// switching. Two batches stay in flight so the GPU never waits on
/// the CPU, and the matrix size adapts so a batch stays short enough for the
/// window server to slip its frames in and for a pause or stop to take effect
/// quickly. A worker thread stands down on its own if the controller's
/// heartbeat goes stale, and a GPU error stops it for good (see `hasFailed`).
/// GPU die sensors count toward the hottest-die reading, so the same emergency
/// stops cover it.
public final class GPULoadGenerator: LoadSink, @unchecked Sendable {
    public let period: TimeInterval
    public let heartbeatTimeout: TimeInterval
    /// Matrix sizes to choose from, smallest first. Each step is 8x the work.
    static let matrixSizes = [512, 1024, 2048]
    /// Longest a batch should take on the GPU.
    public static let maximumBatchSeconds = 0.008
    /// Batches queued on the GPU at once.
    static let batchesInFlight = 2

    public let deviceName: String

    private struct State {
        var duty: Double = 0
        var running = false
        var lastHeartbeat: UInt64 = 0
        var completedBatches = 0
        var failed = false
        var lastBatchSeconds: Double?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let group = DispatchGroup()
    private let queue: any MTLCommandQueue
    private let multiplications: [MPSMatrixMultiplication]
    private let buffers: [any MTLBuffer]

    /// Returns `nil` if this Mac has no GPU that Metal Performance Shaders supports.
    public init?(
        period: TimeInterval = 0.1, heartbeatTimeout: TimeInterval = 3,
        device: (any MTLDevice)? = MTLCreateSystemDefaultDevice()
    ) {
        guard let device, MPSSupportsMTLDevice(device), let queue = device.makeCommandQueue() else { return nil }
        let largest = Self.matrixSizes.last ?? 2048
        let count = largest * largest
        var buffers: [any MTLBuffer] = []
        for seed: UInt64 in [1, 2] {
            guard
                let buffer = device.makeBuffer(
                    length: count * MemoryLayout<Float>.stride, options: .storageModeShared)
            else { return nil }
            // Written in place: no intermediate array to build and copy.
            Self.fillRandomOperands(
                buffer.contents().bindMemory(to: Float.self, capacity: count), count: count, seed: seed)
            buffers.append(buffer)
        }
        // The result is never read.
        guard
            let result = device.makeBuffer(
                length: count * MemoryLayout<Float>.stride, options: .storageModePrivate)
        else { return nil }
        buffers.append(result)
        self.period = period
        self.heartbeatTimeout = heartbeatTimeout
        self.deviceName = device.name
        self.queue = queue
        self.buffers = buffers
        self.multiplications = Self.matrixSizes.map {
            MPSMatrixMultiplication(device: device, resultRows: $0, resultColumns: $0, interiorColumns: $0)
        }
    }

    deinit { stop() }

    /// The default GPU's name if Sahara can heat with it, or `nil`.
    /// Checks the device without building a generator, so `sahara status`
    /// doesn't allocate and fill 48 MB of matrices just to print a name.
    public static var usableDeviceName: String? {
        guard let device = MTLCreateSystemDefaultDevice(), MPSSupportsMTLDevice(device) else { return nil }
        return device.name
    }

    /// Batches finished so far, for tests and diagnostics.
    public var completedBatches: Int { state.withLock { $0.completedBatches } }

    public var isRunning: Bool { state.withLock { $0.running } }

    /// `true` once a GPU error has stopped it for the rest of the session.
    public var hasFailed: Bool { state.withLock { $0.failed } }

    public func start() {
        let nothingToStart = state.withLock { s -> Bool in
            if s.running || s.failed { return true }
            s.running = true
            s.duty = 0
            s.lastHeartbeat = DispatchTime.now().uptimeNanoseconds
            return false
        }
        guard !nothingToStart else { return }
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
        let slots = DispatchSemaphore(value: Self.batchesInFlight)
        var sizeIndex = 0
        defer {
            // Let queued batches finish before the thread (and its buffers) go
            // away, then hand the slots back: libdispatch traps if a semaphore
            // is freed below its starting count.
            var drained = 0
            for _ in 0..<Self.batchesInFlight where slots.wait(timeout: .now() + 1) == .success { drained += 1 }
            for _ in 0..<drained { slots.signal() }
        }

        while true {
            let (duty, running, heartbeat) = state.withLock { ($0.duty, $0.running, $0.lastHeartbeat) }
            guard running else { return }

            let cycleStart = DispatchTime.now().uptimeNanoseconds
            if cycleStart &- heartbeat > timeoutNanos {
                // Watchdog: the controller stopped talking to us. Stand down.
                state.withLock {
                    $0.running = false; $0.duty = 0
                }
                return
            }

            let busyUntil = cycleStart + UInt64(Double(periodNanos) * duty)
            while DispatchTime.now().uptimeNanoseconds < busyUntil {
                guard slots.wait(timeout: .now() + 1) == .success else { continue }
                if state.withLock({ $0.failed }) { return }
                if let seconds = state.withLock({ $0.lastBatchSeconds }) {
                    sizeIndex = Self.nextSizeIndex(sizeIndex, measuredSeconds: seconds)
                }
                // Metal autoreleases its objects, and this thread has no pool of
                // its own: without one they pile up until the session ends.
                let submitted = autoreleasepool { submitBatch(sizeIndex: sizeIndex, onDone: { slots.signal() }) }
                guard submitted else {
                    slots.signal()
                    state.withLock {
                        $0.running = false; $0.duty = 0; $0.failed = true
                    }
                    return
                }
            }
            if state.withLock({ $0.failed }) { return }

            let elapsed = DispatchTime.now().uptimeNanoseconds &- cycleStart
            if elapsed < periodNanos {
                Thread.sleep(forTimeInterval: Double(periodNanos - elapsed) / 1_000_000_000)
            }
        }
    }

    /// Queues one multiplication; `onDone` runs when it finishes. Returns
    /// `false` if the batch couldn't be created.
    private func submitBatch(sizeIndex: Int, onDone: @escaping @Sendable () -> Void) -> Bool {
        guard let commandBuffer = queue.makeCommandBuffer() else { return false }
        let size = Self.matrixSizes[sizeIndex]
        let descriptor = MPSMatrixDescriptor(
            rows: size, columns: size, rowBytes: size * MemoryLayout<Float>.stride, dataType: .float32)
        let matrices = buffers.map { MPSMatrix(buffer: $0, descriptor: descriptor) }
        multiplications[sizeIndex].encode(
            commandBuffer: commandBuffer, leftMatrix: matrices[0], rightMatrix: matrices[1],
            resultMatrix: matrices[2])
        let submitted = DispatchTime.now().uptimeNanoseconds
        commandBuffer.addCompletedHandler { [state] buffer in
            let succeeded = buffer.status == .completed
            let gpuSeconds = buffer.gpuEndTime - buffer.gpuStartTime
            // GPU timestamps can read as zero; fall back to wall-clock time.
            let seconds =
                gpuSeconds > 0
                ? gpuSeconds : Double(DispatchTime.now().uptimeNanoseconds &- submitted) / 1_000_000_000
            state.withLock {
                if succeeded {
                    $0.completedBatches += 1
                    $0.lastBatchSeconds = seconds
                } else {
                    $0.failed = true; $0.running = false; $0.duty = 0
                }
            }
            onDone()
        }
        commandBuffer.commit()
        return true
    }

    /// `count` random operands in `-0.1...0.1`; see `fillRandomOperands`.
    static func randomOperands(count: Int, seed: UInt64) -> [Float] {
        [Float](unsafeUninitializedCapacity: count) { values, initialized in
            if let start = values.baseAddress { fillRandomOperands(start, count: count, seed: seed) }
            initialized = count
        }
    }

    /// Writes `count` random operands in `-0.1...0.1` to `destination`, with
    /// random signs and mantissas so the multipliers' bits keep switching.
    /// Random signs make products mostly cancel, so results stay small however
    /// large the matrix. Uses a SplitMix64 generator: fast, and deterministic
    /// for a given seed.
    static func fillRandomOperands(_ destination: UnsafeMutablePointer<Float>, count: Int, seed: UInt64) {
        var state = seed
        for index in 0..<count {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            // Top 24 bits give a uniform value in 0..<1.
            let unit = Float(z >> 40) / Float(1 << 24)
            destination[index] = (unit * 2 - 1) * 0.1
        }
    }

    /// Picks the matrix size for the next batch: one step smaller if the last
    /// batch ran over `maximumBatchSeconds`, one step larger if even 8x the
    /// work would still fit.
    static func nextSizeIndex(_ index: Int, measuredSeconds: Double) -> Int {
        if measuredSeconds > maximumBatchSeconds { return max(index - 1, 0) }
        if measuredSeconds * 8 <= maximumBatchSeconds { return min(index + 1, matrixSizes.count - 1) }
        return index
    }
}
