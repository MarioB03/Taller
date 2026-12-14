import Testing
@testable import TallerCore

@Suite struct SyntaxHighlighterTests {
    /// El texto de cada token, con su clase: así el test se lee sin contar posiciones.
    private func tokens(_ text: String, _ language: SyntaxHighlighter.Language) -> [String] {
        let units = Array(text.utf16)
        return SyntaxHighlighter.tokens(in: text, language: language).map { token in
            let piece = String(decoding: units[token.range], as: UTF16.self)
            return "\(token.kind):\(piece)"
        }
    }

    @Test func elLenguajeSaleDeLaExtension() {
        #expect(SyntaxHighlighter.language(forPath: "/r/App.swift") == .cLike(.swift))
        #expect(SyntaxHighlighter.language(forPath: "/r/index.TS") == .cLike(.javaScript))
        #expect(SyntaxHighlighter.language(forPath: "/r/script.py") == .hashComment(.python))
        #expect(SyntaxHighlighter.language(forPath: "/r/run.sh") == .hashComment(.shell))
        #expect(SyntaxHighlighter.language(forPath: "/r/datos.json") == .json)
        #expect(SyntaxHighlighter.language(forPath: "/r/notas.txt") == nil)
        #expect(SyntaxHighlighter.language(forPath: "/r/Makefile") == nil)
    }

    @Test func swiftPalabrasCadenasComentariosYNumeros() {
        #expect(tokens("let a = \"hola\" // fin", .cLike(.swift)) == ["keyword:let", "string:\"hola\"", "comment:// fin"])
        #expect(tokens("func f() { return 42 }", .cLike(.swift)) == ["keyword:func", "keyword:return", "number:42"])
        #expect(tokens("/* a\nb */ x", .cLike(.swift)) == ["comment:/* a\nb */"])
        #expect(tokens("\"a \\\" b\"", .cLike(.swift)) == ["string:\"a \\\" b\""])
        // Un identificador que contiene una palabra clave no es palabra clave.
        #expect(tokens("letra = 0x1F", .cLike(.swift)) == ["number:0x1F"])
    }

    @Test func cadenaSinCerrarAcabaEnElFinDeLinea() {
        #expect(tokens("let s = \"abierta\nlet t", .cLike(.swift)) == ["keyword:let", "string:\"abierta", "keyword:let"])
    }

    @Test func pythonYShellUsanAlmohadilla() {
        #expect(tokens("def f(): # nota", .hashComment(.python)) == ["keyword:def", "comment:# nota"])
        #expect(tokens("echo 'a#b' # c", .hashComment(.shell)) == ["keyword:echo", "string:'a#b'", "comment:# c"])
    }

    @Test func jsonClavesYValores() {
        #expect(tokens("{\"a\": true, \"b\": -1.5}", .json) == ["string:\"a\"", "keyword:true", "string:\"b\"", "number:-1.5"])
    }

    @Test func htmlCssYSqlPorExtension() {
        #expect(SyntaxHighlighter.language(forPath: "/r/index.html") == .markup)
        #expect(SyntaxHighlighter.language(forPath: "/r/Info.plist") == .markup)
        #expect(SyntaxHighlighter.language(forPath: "/r/icono.svg") == .markup)
        #expect(SyntaxHighlighter.language(forPath: "/r/estilo.css") == .css)
        #expect(SyntaxHighlighter.language(forPath: "/r/estilo.scss") == .css)
        #expect(SyntaxHighlighter.language(forPath: "/r/consulta.SQL") == .sql)
    }

    @Test func htmlEtiquetasAtributosYComentarios() {
        #expect(tokens("<a href=\"/x\">Hola</a>", .markup)
            == ["tag:a", "attribute:href", "string:\"/x\"", "tag:a"])
        #expect(tokens("<!-- nota --><br/>", .markup) == ["comment:<!-- nota -->", "tag:br"])
        #expect(tokens("<!DOCTYPE html>", .markup) == ["keyword:!DOCTYPE"])
        // El texto fuera de las etiquetas no se colorea, aunque tenga comillas.
        #expect(tokens("<p>dice \"hola\"</p>", .markup) == ["tag:p", "tag:p"])
        #expect(tokens("<input disabled value='a b'>", .markup)
            == ["tag:input", "attribute:disabled", "attribute:value", "string:'a b'"])
    }

    @Test func cssSelectoresPropiedadesYValores() {
        #expect(tokens(".boton, #id a { color: #fff; margin: 4px 0; }", .css)
            == ["tag:.boton", "tag:#id", "tag:a", "attribute:color", "number:#fff", "attribute:margin", "number:4px", "number:0"])
        #expect(tokens("/* c */ @media (max-width: 600px) {}", .css)
            == ["comment:/* c */", "keyword:@media", "attribute:max-width", "number:600px"])
        #expect(tokens("a { content: \"x\" !important }", .css)
            == ["tag:a", "attribute:content", "string:\"x\"", "keyword:!important"])
        // En las reglas anidadas (SCSS) un `&:hover` sigue siendo selector.
        #expect(tokens("a { &:hover { color: red } }", .css)
            == ["tag:a", "tag:&:hover", "attribute:color"])
    }

    @Test func sqlSinDistinguirMayusculas() {
        #expect(tokens("SELECT nombre FROM t WHERE id = 3 -- fin", .sql)
            == ["keyword:SELECT", "keyword:FROM", "keyword:WHERE", "number:3", "comment:-- fin"])
        #expect(tokens("select count(*) from t where n = 'O''Brien'", .sql)
            == ["keyword:select", "keyword:count", "keyword:from", "keyword:where", "string:'O''Brien'"])
    }

    @Test func losRangosSonUTF16() {
        #expect(tokens("let ñ = \"🙂\"", .cLike(.swift)) == ["keyword:let", "string:\"🙂\""])
    }
}
