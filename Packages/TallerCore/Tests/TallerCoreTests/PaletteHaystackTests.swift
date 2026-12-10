import Testing
@testable import TallerCore

/// La búsqueda con el texto ya normalizado da lo mismo que `matches(_:fields:)`.
@Suite("PaletteSearch.haystack")
struct PaletteHaystackTests {
    @Test(arguments: [
        ("tal", true), ("TALLER main", true), ("cafe", true), ("café ios", true),
        ("main\nios", true), ("tallermain", false), ("android", false), ("", true),
    ])
    func igualQueMatches(_ query: String, _ expected: Bool) {
        let fields = ["Taller", "Empresa/Café", "main ios"]
        let fast = PaletteSearch.matches(tokens: PaletteSearch.tokens(query), haystack: PaletteSearch.haystack(fields))
        #expect(fast == expected)
        #expect(fast == PaletteSearch.matches(query, fields: fields))
    }
}
