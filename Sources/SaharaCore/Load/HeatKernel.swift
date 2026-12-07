/// Arithmetic that keeps a core's vector units busy, to turn electricity into heat.
///
/// Sixteen independent chains of 4-wide vector multiplies and adds give the core
/// enough parallel work to fill its floating-point pipelines. A single chain,
/// where each step waits on the last, left most of the core idle: in a
/// 60-second benchmark on an M3 Pro this kernel did about 34 times the
/// arithmetic and heated the chip about 1.5 times faster.
///
/// Each chain computes `x = x * 0.9999 + 0.0001`, which converges to 1, so
/// values stay finite however long it runs.
struct HeatKernel {
    private var a0, a1, a2, a3, a4, a5, a6, a7: SIMD4<Float>
    private var a8, a9, a10, a11, a12, a13, a14, a15: SIMD4<Float>

    init() {
        func seed(_ index: Float) -> SIMD4<Float> { SIMD4(0.50, 0.51, 0.52, 0.53) + index * 0.04 }
        (a0, a1, a2, a3, a4, a5, a6, a7) = (seed(0), seed(1), seed(2), seed(3), seed(4), seed(5), seed(6), seed(7))
        (a8, a9, a10, a11, a12, a13, a14, a15) = (
            seed(8), seed(9), seed(10), seed(11), seed(12), seed(13), seed(14), seed(15)
        )
    }

    /// Runs `rounds` rounds of 16 vector multiplies and 16 vector adds.
    mutating func run(rounds: Int) {
        let m = SIMD4<Float>(repeating: 0.9999)
        let c = SIMD4<Float>(repeating: 0.0001)
        // Locals stay in registers; stored properties might not.
        var (b0, b1, b2, b3, b4, b5, b6, b7) = (a0, a1, a2, a3, a4, a5, a6, a7)
        var (b8, b9, b10, b11, b12, b13, b14, b15) = (a8, a9, a10, a11, a12, a13, a14, a15)
        for _ in 0..<rounds {
            b0 = b0 * m + c
            b1 = b1 * m + c
            b2 = b2 * m + c
            b3 = b3 * m + c
            b4 = b4 * m + c
            b5 = b5 * m + c
            b6 = b6 * m + c
            b7 = b7 * m + c
            b8 = b8 * m + c
            b9 = b9 * m + c
            b10 = b10 * m + c
            b11 = b11 * m + c
            b12 = b12 * m + c
            b13 = b13 * m + c
            b14 = b14 * m + c
            b15 = b15 * m + c
        }
        (a0, a1, a2, a3, a4, a5, a6, a7) = (b0, b1, b2, b3, b4, b5, b6, b7)
        (a8, a9, a10, a11, a12, a13, a14, a15) = (b8, b9, b10, b11, b12, b13, b14, b15)
    }

    /// Sum of every lane. Using it keeps the optimiser from deleting the work.
    var checksum: Float {
        let low = (a0 + a1 + a2 + a3) + (a4 + a5 + a6 + a7)
        let high = (a8 + a9 + a10 + a11) + (a12 + a13 + a14 + a15)
        return (low + high).sum()
    }
}
