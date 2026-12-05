import Testing

@testable import SaharaCLI

@Suite("Key parsing")
struct KeyTests {
    @Test func parsesArrowKeysInBothModes() {
        #expect(Key.parse([0x1B, 0x5B, 0x41, 0x1B, 0x5B, 0x42]) == [.up, .down])
        #expect(Key.parse([0x1B, 0x4F, 0x43, 0x1B, 0x4F, 0x44]) == [.right, .left])
    }

    @Test func parsesControlAndPrintableKeys() {
        #expect(Key.parse([0x0D, 0x0A]) == [.enter, .enter])
        #expect(Key.parse([0x7F, 0x03]) == [.backspace, .interrupt])
        #expect(Key.parse(Array("q1 ".utf8)) == [.character("q"), .character("1"), .character(" ")])
    }

    @Test func treatsLoneEscapeAsEscape() {
        #expect(Key.parse([0x1B]) == [.escape])
        #expect(Key.parse([0x1B, 0x5B]) == [.escape, .character("[")])
    }

    @Test func ignoresUnknownSequencesAndNonASCII() {
        #expect(Key.parse([0x1B, 0x5B, 0x5A]).isEmpty)
        #expect(Key.parse(Array("é".utf8)).isEmpty)
        #expect(Key.parse([]).isEmpty)
    }
}
