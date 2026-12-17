import Foundation
import Testing
@testable import TallerCore

@Suite("TerminalDirectory")
struct TerminalDirectoryTests {
    /// `builtin cd`: una función `cd` del usuario (zoxide con `--cmd cd`) no la intercepta.
    @Test func cdBorraLoEscritoYEntrecomilla() {
        #expect(TerminalDirectory.cdKeystrokes(to: "/tmp/it's") == "\u{15}builtin cd -- '/tmp/it'\\''s'\r")
        #expect(TerminalDirectory.cdKeystrokes(to: "/a b/$HOME") == "\u{15}builtin cd -- '/a b/$HOME'\r")
    }

    /// Una terminal que siguió un `cd` a una carpeta que luego desaparece arranca en la primera
    /// madre que exista; una sesión de Claude Code no (se queda como carpeta que falta).
    @Test func carpetaDeArranqueSubeSiFalta() {
        let dirs: Set<String> = ["/Users/a", "/Users/a/x", "/"]
        let exists: (String) -> Bool = { dirs.contains($0) }
        #expect(TerminalDirectory.launchPath(stored: "/Users/a/x", kind: .terminal, isDirectory: exists) == "/Users/a/x")
        #expect(TerminalDirectory.launchPath(stored: "/Users/a/x/tmp/b", kind: .terminal, isDirectory: exists) == "/Users/a/x")
        #expect(TerminalDirectory.launchPath(stored: "/Volumes/USB/p", kind: .terminal, isDirectory: exists) == "/")
        #expect(TerminalDirectory.launchPath(stored: "/Users/a/x/tmp", kind: .claude, isDirectory: exists) == "/Users/a/x/tmp")
    }

    @Test func sigueSoloCarpetasLocalesNuevas() {
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .local("/tmp/x")) == "/tmp/x")
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .local("/tmp/")) == nil)
        #expect(TerminalDirectory.followedPath(current: "/tmp/x", reported: .local("/tmp/x/../")) == "/tmp")
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .remote) == nil)
        #expect(TerminalDirectory.followedPath(current: "/tmp", reported: .unknown) == nil)
    }
}
