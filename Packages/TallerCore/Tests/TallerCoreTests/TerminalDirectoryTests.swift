import Foundation
import Testing
@testable import TallerCore

@Suite("TerminalDirectory")
struct TerminalDirectoryTests {
    @Test func cdBorraLoEscritoYEntrecomilla() {
        #expect(TerminalDirectory.cdKeystrokes(to: "/tmp/it's") == "\u{15}cd -- '/tmp/it'\\''s'\r")
        #expect(TerminalDirectory.cdKeystrokes(to: "/a b/$HOME") == "\u{15}cd -- '/a b/$HOME'\r")
    }

    @Test func sigueSoloCarpetasLocalesNuevas() {
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .local("/tmp/x")) == "/tmp/x")
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .local("/tmp/")) == nil)
        #expect(TerminalDirectory.followedPath(current: "/tmp/x", reported: .local("/tmp/x/../")) == "/tmp")
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .remote) == nil)
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .unknown) == nil)
    }
}
