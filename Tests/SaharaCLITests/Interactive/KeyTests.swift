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
        #expect(Key.parse([0x1B, 0x1B]) == [.escape, .escape])
    }

    // Regression: parameter bytes used to leak as characters, so Delete sent "3"
    // and switched to the toasty preset.
    @Test(arguments: [
        "\u{1B}[3~",  // Delete
        "\u{1B}[15~",  // F5
        "\u{1B}[H",  // Home
        "\u{1B}[200~",  // Bracketed paste start
        "\u{1B}[",  // Truncated
    ])
    func swallowsWholeEscapeSequences(sequence: String) {
        #expect(Key.parse(Array(sequence.utf8)).isEmpty)
    }

    @Test func decodesModifiedArrowsAsArrows() {
        #expect(Key.parse(Array("\u{1B}[1;2A".utf8)) == [.up])
        #expect(Key.parse(Array("\u{1B}[1;5D".utf8)) == [.left])
    }

    @Test func ignoresOptionModifiedKeys() {
        #expect(Key.parse(Array("\u{1B}k".utf8)).isEmpty)
        #expect(Key.parse(Array("\u{1B}kq".utf8)) == [.character("q")])
    }

    @Test func detectsSequencesSplitAcrossReads() {
        #expect(Key.endsWithIncompleteEscape([0x1B]))
        #expect(Key.endsWithIncompleteEscape(Array("\u{1B}[".utf8)))
        #expect(Key.endsWithIncompleteEscape(Array("q\u{1B}[1;2".utf8)))
        #expect(!Key.endsWithIncompleteEscape(Array("\u{1B}[A".utf8)))
        #expect(!Key.endsWithIncompleteEscape(Array("\u{1B}k".utf8)))
        #expect(!Key.endsWithIncompleteEscape(Array("abc".utf8)))
    }

    @Test func ignoresUnknownSequencesAndNonASCII() {
        #expect(Key.parse([0x1B, 0x5B, 0x5A]).isEmpty)
        #expect(Key.parse(Array("é".utf8)).isEmpty)
        #expect(Key.parse([]).isEmpty)
    }
}
