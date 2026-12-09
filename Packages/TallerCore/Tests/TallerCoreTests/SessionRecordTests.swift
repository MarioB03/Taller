import Foundation
import Testing
@testable import TallerCore

@Suite struct SessionRecordTests {
    @Test func parentIDAusenteEsNil() throws {
        let json = #"{"id":"\#(UUID().uuidString)","path":"/tmp/a"}"#
        let record = try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
        #expect(record.parentID == nil)
    }

    @Test func parentIDNilNoSeEscribe() throws {
        let data = try JSONEncoder().encode(SessionRecord(path: "/tmp/a"))
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("parentID"))
    }

    @Test func parentIDIdaYVuelta() throws {
        let parent = UUID()
        let record = SessionRecord(path: "/tmp/a", parentID: parent)
        let data = try JSONEncoder().encode(record)
        #expect(String(decoding: data, as: UTF8.self).contains(parent.uuidString))
        let back = try JSONDecoder().decode(SessionRecord.self, from: data)
        #expect(back == record)
        #expect(back.parentID == parent)
    }

    @Test func registroAntiguoEsClaude() throws {
        let json = #"{"id":"\#(UUID().uuidString)","path":"/tmp/a"}"#
        let record = try JSONDecoder().decode(SessionRecord.self, from: Data(json.utf8))
        #expect(record.kind == .claude)
    }

    @Test func terminalIdaYVuelta() throws {
        let record = SessionRecord(path: "/tmp/a", kind: .terminal)
        let data = try JSONEncoder().encode(record)
        let back = try JSONDecoder().decode(SessionRecord.self, from: data)
        #expect(back == record)
        #expect(back.kind == .terminal)
    }

    @Test func claudeNoEscribeKind() throws {
        let data = try JSONEncoder().encode(SessionRecord(path: "/tmp/a"))
        #expect(!String(decoding: data, as: UTF8.self).contains("kind"))
    }
}
