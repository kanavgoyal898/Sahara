import Testing

@testable import SaharaCLI

@Suite("Text layout")
struct TextLayoutTests {
    let styled = Terminal(isInteractive: true).paint("72.0 °C", 33)

    @Test func measuresVisibleWidthIgnoringEscapes() {
        #expect(TextLayout.width("abc") == 3)
        #expect(TextLayout.width(styled) == 7)
        #expect(TextLayout.width("╭─ █░▁ ─╮") == 9)
    }

    @Test func padsStyledTextByVisibleWidth() {
        #expect(TextLayout.width(TextLayout.padRight(styled, to: 10)) == 10)
        #expect(TextLayout.width(TextLayout.padLeft(styled, to: 10)) == 10)
        #expect(TextLayout.padLeft("5%", to: 4) == "  5%")
    }

    @Test func truncatesWithoutBreakingEscapes() {
        let cut = TextLayout.truncate(styled + " and more", to: 4)
        #expect(TextLayout.width(cut) == 4)
        #expect(cut.hasSuffix("\u{1B}[0m"))
        #expect(TextLayout.truncate("short", to: 10) == "short")
    }

    @Test func plainTextTruncatesWithoutEscapesAndCanAddEllipsis() {
        #expect(TextLayout.truncate("abcdefgh", to: 4) == "abcd")
        #expect(TextLayout.truncate("abcdefgh", to: 4, ellipsis: "…") == "abc…")
        #expect(TextLayout.width(TextLayout.truncate(styled + " more", to: 5, ellipsis: "…")) == 5)
    }
}
