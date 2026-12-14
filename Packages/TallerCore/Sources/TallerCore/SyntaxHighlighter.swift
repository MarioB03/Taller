import Foundation

/// Resaltado de sintaxis sencillo para el visor de ficheros: palabras clave, cadenas, comentarios
/// y números, por familias de lenguajes. No es un analizador: se equivoca en casos raros (una
/// expresión regular de JavaScript, un heredoc), y eso solo cambia colores.
public enum SyntaxHighlighter {
    public enum Language: Equatable, Sendable {
        /// Comentarios `//` y `/* */`.
        case cLike(CLike)
        /// Comentarios `#`.
        case hashComment(Hash)
        case json
        /// HTML, XML, plist, SVG: etiquetas, atributos y sus valores, comentarios `<!-- -->`.
        case markup
        /// CSS, SCSS, Less: selectores, propiedades y valores.
        case css
        /// SQL: palabras clave sin distinguir mayúsculas, comentarios `--` y `/* */`.
        case sql
    }

    public enum CLike: Equatable, Sendable {
        case swift, javaScript, kotlin, java, go, rust, c, cSharp, dart
    }

    public enum Hash: Equatable, Sendable {
        case python, shell, ruby, yaml, toml
    }

    public enum TokenKind: Equatable, Sendable {
        case keyword, string, comment, number
        /// Nombre de etiqueta (HTML) o selector (CSS).
        case tag
        /// Atributo (HTML) o propiedad (CSS).
        case attribute
    }

    public struct Token: Equatable, Sendable {
        /// En unidades UTF-16, como `NSRange`.
        public var range: Range<Int>
        public var kind: TokenKind
    }

    /// Por encima de este tamaño (unidades UTF-16) no se resalta: tardaría y no aporta.
    public static let maxLength = 400_000

    public static func language(forPath path: String) -> Language? {
        switch (path as NSString).pathExtension.lowercased() {
        case "swift": .cLike(.swift)
        case "js", "jsx", "ts", "tsx", "mjs", "cjs": .cLike(.javaScript)
        case "kt", "kts": .cLike(.kotlin)
        case "java": .cLike(.java)
        case "go": .cLike(.go)
        case "rs": .cLike(.rust)
        case "c", "h", "m", "mm", "cpp", "cc", "hpp": .cLike(.c)
        case "cs": .cLike(.cSharp)
        case "dart": .cLike(.dart)
        case "py": .hashComment(.python)
        case "sh", "bash", "zsh", "fish": .hashComment(.shell)
        case "rb": .hashComment(.ruby)
        case "yml", "yaml": .hashComment(.yaml)
        case "toml": .hashComment(.toml)
        case "json", "jsonl": .json
        case "html", "htm", "xhtml", "xml", "plist", "svg", "storyboard", "xib", "vue": .markup
        case "css", "scss", "sass", "less": .css
        case "sql", "psql": .sql
        default: nil
        }
    }

    public static func tokens(in text: String, language: Language) -> [Token] {
        let units = Array(text.utf16)
        guard units.count <= maxLength else { return [] }
        switch language {
        case .markup:
            var scanner = MarkupScanner(units: units)
            return scanner.run()
        case .css:
            var scanner = CSSScanner(units: units)
            return scanner.run()
        default:
            var scanner = Scanner(units: units, language: language)
            return scanner.run()
        }
    }

    // MARK: Palabras clave

    static func keywords(for language: Language) -> Set<String> {
        switch language {
        case .json: ["true", "false", "null"]
        case .markup, .css: []
        case .sql: sqlKeywords
        case .cLike(let family): cLikeKeywords(family)
        case .hashComment(let family): hashKeywords(family)
        }
    }

    private static func cLikeKeywords(_ family: CLike) -> Set<String> {
        switch family {
        case .swift: ["let", "var", "func", "return", "if", "else", "guard", "for", "in", "while", "repeat", "switch", "case", "default", "break", "continue", "struct", "class", "enum", "protocol", "extension", "import", "private", "fileprivate", "public", "internal", "open", "static", "final", "init", "deinit", "self", "Self", "super", "nil", "true", "false", "try", "throw", "throws", "rethrows", "async", "await", "do", "catch", "where", "as", "is", "some", "any", "typealias", "associatedtype", "inout", "mutating", "nonisolated", "override", "lazy", "weak", "unowned", "defer", "get", "set", "willSet", "didSet", "actor", "convenience", "required", "subscript", "operator", "fallthrough"]
        case .javaScript: ["const", "let", "var", "function", "return", "if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "class", "extends", "new", "this", "super", "import", "export", "from", "as", "async", "await", "try", "catch", "finally", "throw", "typeof", "instanceof", "in", "of", "null", "undefined", "true", "false", "interface", "type", "enum", "implements", "public", "private", "protected", "readonly", "static", "yield", "delete", "void"]
        case .kotlin: ["val", "var", "fun", "return", "if", "else", "when", "for", "while", "do", "class", "object", "interface", "data", "sealed", "enum", "import", "package", "private", "public", "internal", "protected", "override", "open", "companion", "this", "super", "null", "true", "false", "try", "catch", "finally", "throw", "is", "as", "in", "suspend", "lateinit", "by"]
        case .java: ["class", "interface", "enum", "extends", "implements", "import", "package", "public", "private", "protected", "static", "final", "abstract", "void", "int", "long", "double", "float", "boolean", "char", "byte", "short", "return", "if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "new", "this", "super", "null", "true", "false", "try", "catch", "finally", "throw", "throws", "instanceof", "var", "record"]
        case .go: ["package", "import", "func", "return", "if", "else", "for", "range", "switch", "case", "default", "break", "continue", "go", "defer", "select", "chan", "map", "struct", "interface", "type", "var", "const", "nil", "true", "false", "fallthrough", "goto"]
        case .rust: ["fn", "let", "mut", "return", "if", "else", "match", "for", "in", "while", "loop", "break", "continue", "struct", "enum", "trait", "impl", "use", "mod", "pub", "crate", "self", "Self", "super", "true", "false", "as", "where", "async", "await", "move", "ref", "static", "const", "type", "unsafe", "dyn"]
        case .c: ["int", "char", "float", "double", "void", "long", "short", "unsigned", "signed", "const", "static", "extern", "struct", "union", "enum", "typedef", "return", "if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "goto", "sizeof", "NULL", "nil", "YES", "NO", "self", "true", "false", "class", "public", "private", "protected", "namespace", "template", "new", "delete", "this", "auto", "bool", "@interface", "@implementation", "@end", "@property", "#include", "#import", "#define", "#if", "#endif", "#ifdef", "#ifndef", "#else", "#pragma"]
        case .cSharp: ["class", "interface", "struct", "enum", "namespace", "using", "public", "private", "protected", "internal", "static", "readonly", "const", "void", "int", "string", "bool", "var", "return", "if", "else", "for", "foreach", "in", "while", "do", "switch", "case", "default", "break", "continue", "new", "this", "base", "null", "true", "false", "try", "catch", "finally", "throw", "async", "await", "override", "virtual", "abstract", "sealed", "record"]
        case .dart: ["class", "extends", "implements", "with", "mixin", "enum", "import", "export", "library", "part", "final", "const", "var", "void", "dynamic", "return", "if", "else", "for", "in", "while", "do", "switch", "case", "default", "break", "continue", "new", "this", "super", "null", "true", "false", "try", "catch", "finally", "throw", "async", "await", "late", "required", "static"]
        }
    }

    /// En minúsculas: el escáner compara sin distinguir mayúsculas.
    static let sqlKeywords: Set<String> = ["select", "from", "where", "and", "or", "not", "in", "is", "null", "like", "between", "exists", "insert", "into", "values", "update", "set", "delete", "create", "table", "view", "index", "unique", "primary", "key", "foreign", "references", "drop", "alter", "add", "column", "constraint", "default", "join", "inner", "left", "right", "full", "outer", "cross", "on", "using", "as", "distinct", "group", "by", "order", "asc", "desc", "having", "limit", "offset", "union", "all", "intersect", "except", "case", "when", "then", "else", "end", "with", "recursive", "returning", "begin", "commit", "rollback", "transaction", "if", "true", "false", "count", "sum", "avg", "min", "max", "coalesce", "cast", "integer", "int", "bigint", "smallint", "text", "varchar", "char", "boolean", "date", "timestamp", "numeric", "decimal", "real", "float", "serial", "trigger", "function", "procedure", "returns", "language", "grant", "revoke", "schema", "database", "cascade", "autoincrement", "pragma", "explain"]

    private static func hashKeywords(_ family: Hash) -> Set<String> {
        switch family {
        case .python: ["def", "class", "return", "if", "elif", "else", "for", "while", "in", "not", "and", "or", "is", "import", "from", "as", "with", "try", "except", "finally", "raise", "pass", "break", "continue", "lambda", "yield", "None", "True", "False", "global", "nonlocal", "async", "await", "self"]
        case .shell: ["if", "then", "else", "elif", "fi", "for", "in", "do", "done", "while", "until", "case", "esac", "function", "return", "local", "export", "echo", "exit", "set", "unset", "source", "readonly", "shift", "true", "false"]
        case .ruby: ["def", "end", "class", "module", "return", "if", "elsif", "else", "unless", "case", "when", "for", "in", "while", "until", "do", "begin", "rescue", "ensure", "raise", "yield", "self", "nil", "true", "false", "require", "attr_reader", "attr_accessor", "puts"]
        case .yaml, .toml: ["true", "false", "null", "yes", "no", "on", "off"]
        }
    }
}

/// Recorre el texto una vez, de izquierda a derecha.
private struct Scanner {
    let units: [UInt16]
    let language: SyntaxHighlighter.Language
    let keywords: Set<String>
    var index = 0
    var tokens: [SyntaxHighlighter.Token] = []

    init(units: [UInt16], language: SyntaxHighlighter.Language) {
        self.units = units
        self.language = language
        keywords = SyntaxHighlighter.keywords(for: language)
    }

    private static let newline: UInt16 = 0x0A

    private func at(_ offset: Int) -> UInt16? {
        let position = index + offset
        return position < units.count ? units[position] : nil
    }

    private func isIdentifierUnit(_ unit: UInt16) -> Bool {
        (0x30...0x39).contains(unit) || (0x41...0x5A).contains(unit) || (0x61...0x7A).contains(unit) || unit == 0x5F
    }

    private func isDigit(_ unit: UInt16?) -> Bool {
        guard let unit else { return false }
        return (0x30...0x39).contains(unit)
    }

    private var lineCommentStart: [UInt16] {
        switch language {
        case .cLike: Array("//".utf16)
        case .hashComment: Array("#".utf16)
        case .sql: Array("--".utf16)
        case .json, .markup, .css: []
        }
    }

    private var quotes: Set<UInt16> {
        switch language {
        case .json: [0x22]
        case .sql: [0x22, 0x27, 0x60]
        case .markup, .css: []
        case .cLike(.swift), .cLike(.rust): [0x22]
        case .cLike(.javaScript), .cLike(.go): [0x22, 0x27, 0x60]
        case .cLike: [0x22, 0x27]
        case .hashComment: [0x22, 0x27]
        }
    }

    private var hasTripleQuotes: Bool {
        switch language {
        case .cLike(.swift), .cLike(.kotlin), .cLike(.dart), .hashComment(.python): true
        default: false
        }
    }

    private func matches(_ pattern: [UInt16]) -> Bool {
        guard !pattern.isEmpty, index + pattern.count <= units.count else { return false }
        return Array(units[index..<index + pattern.count]) == pattern
    }

    mutating func run() -> [SyntaxHighlighter.Token] {
        let lineComment = lineCommentStart
        let quotes = quotes
        while index < units.count {
            let unit = units[index]
            if matches(lineComment) {
                let start = index
                while index < units.count, units[index] != Self.newline { index += 1 }
                add(start, .comment)
            } else if language.hasBlockComments, matches(Array("/*".utf16)) {
                let start = index
                index += 2
                while index < units.count, !matches(Array("*/".utf16)) { index += 1 }
                index = min(index + 2, units.count)
                add(start, .comment)
            } else if quotes.contains(unit) {
                scanString(quote: unit)
            } else if isDigit(unit) || (unit == 0x2D && language == .json && isDigit(at(1))) {
                let previous = index > 0 ? units[index - 1] : 0x20
                guard !isIdentifierUnit(previous) else { index += 1; continue }
                let start = index
                index += 1
                while let next = at(0), isIdentifierUnit(next) || next == 0x2E { index += 1 }
                add(start, .number)
            } else if isIdentifierUnit(unit) || unit == 0x40 || unit == 0x23 {
                let start = index
                index += 1
                while let next = at(0), isIdentifierUnit(next) { index += 1 }
                let word = String(decoding: units[start..<index], as: UTF16.self)
                if keywords.contains(language == .sql ? word.lowercased() : word) { add(start, .keyword) }
            } else {
                index += 1
            }
        }
        return tokens
    }

    /// Una cadena hasta su comilla de cierre, saltando los escapes. Sin cerrar, acaba con la línea
    /// (salvo las de triple comilla, que pueden ocupar varias).
    private mutating func scanString(quote: UInt16) {
        let start = index
        let triple = [quote, quote, quote]
        if hasTripleQuotes, quote == 0x22 || quote == 0x27, matches(triple) {
            index += 3
            while index < units.count, !matches(triple) {
                index += units[index] == 0x5C ? 2 : 1
            }
            index = min(index + 3, units.count)
            add(start, .string)
            return
        }
        index += 1
        while index < units.count {
            let unit = units[index]
            // En SQL la comilla se escapa doblándola (`'O''Brien'`), no con `\`.
            if language == .sql {
                if unit == quote, at(1) == quote { index += 2; continue }
            } else if unit == 0x5C {
                index += 2
                continue
            }
            if unit == quote { index += 1; break }
            if unit == Self.newline, quote != 0x60 { break }
            index += 1
        }
        index = min(index, units.count)
        add(start, .string)
    }

    private mutating func add(_ start: Int, _ kind: SyntaxHighlighter.TokenKind) {
        guard index > start else { return }
        tokens.append(.init(range: start..<index, kind: kind))
    }
}

extension SyntaxHighlighter.Language {
    var hasBlockComments: Bool {
        switch self {
        case .cLike, .sql: true
        default: false
        }
    }
}

// MARK: HTML y XML

/// Colorea solo dentro de las etiquetas: el texto entre ellas es contenido, no código.
private struct MarkupScanner {
    let units: [UInt16]
    var index = 0
    var tokens: [SyntaxHighlighter.Token] = []

    private func at(_ offset: Int) -> UInt16? {
        let position = index + offset
        return position < units.count ? units[position] : nil
    }

    private func matches(_ text: String) -> Bool {
        let pattern = Array(text.utf16)
        guard index + pattern.count <= units.count else { return false }
        return Array(units[index..<index + pattern.count]) == pattern
    }

    private static func isNameUnit(_ unit: UInt16) -> Bool {
        (0x30...0x39).contains(unit) || (0x41...0x5A).contains(unit) || (0x61...0x7A).contains(unit)
            || unit == 0x5F || unit == 0x2D || unit == 0x2E || unit == 0x3A || unit >= 0x80
    }

    private static func isSpace(_ unit: UInt16) -> Bool {
        unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D
    }

    mutating func run() -> [SyntaxHighlighter.Token] {
        while index < units.count {
            guard units[index] == 0x3C else { index += 1; continue } // <
            if matches("<!--") {
                let start = index
                index += 4
                while index < units.count, !matches("-->") { index += 1 }
                index = min(index + 3, units.count)
                add(start, .comment)
                continue
            }
            index += 1
            guard let next = at(0) else { break }
            if next == 0x21 || next == 0x3F { // <!DOCTYPE, <?xml
                let start = index
                index += 1
                while let unit = at(0), Self.isNameUnit(unit) { index += 1 }
                add(start, .keyword)
                if next == 0x21 {
                    while let unit = at(0), unit != 0x3E { index += 1 }
                } else {
                    attributes()
                }
                continue
            }
            if next == 0x2F { index += 1 } // </
            guard let first = at(0), Self.isNameUnit(first), first != 0x2D, first != 0x2E else { continue }
            let start = index
            while let unit = at(0), Self.isNameUnit(unit) { index += 1 }
            add(start, .tag)
            attributes()
        }
        return tokens
    }

    /// Los atributos de una etiqueta, hasta su `>`.
    private mutating func attributes() {
        while let unit = at(0), unit != 0x3E {
            if Self.isSpace(unit) || unit == 0x2F || unit == 0x3F || unit == 0x3D {
                index += 1
            } else if unit == 0x22 || unit == 0x27 {
                let start = index
                index += 1
                while let next = at(0), next != unit { index += 1 }
                index = min(index + 1, units.count)
                add(start, .string)
            } else {
                let start = index
                while let next = at(0), !Self.isSpace(next), next != 0x3D, next != 0x3E, next != 0x2F || at(1) != 0x3E {
                    index += 1
                }
                // Lo que va justo después de `=` sin comillas es un valor, no un atributo.
                let previous = start > 0 ? units[start - 1] : 0
                add(start, previous == 0x3D ? .string : .attribute)
            }
        }
    }

    private mutating func add(_ start: Int, _ kind: SyntaxHighlighter.TokenKind) {
        guard index > start else { return }
        tokens.append(.init(range: start..<index, kind: kind))
    }
}

// MARK: CSS

/// Fuera de las llaves, selectores; dentro, declaraciones `propiedad: valor`, salvo que lo que
/// viene acabe en `{` (una regla anidada de SCSS, que vuelve a ser selector).
private struct CSSScanner {
    let units: [UInt16]
    var index = 0
    var tokens: [SyntaxHighlighter.Token] = []

    private enum Context { case selector, property, value, atRule }

    private func at(_ offset: Int) -> UInt16? {
        let position = index + offset
        return position < units.count ? units[position] : nil
    }

    private func matches(_ text: String) -> Bool {
        let pattern = Array(text.utf16)
        guard index + pattern.count <= units.count else { return false }
        return Array(units[index..<index + pattern.count]) == pattern
    }

    private static func isSpace(_ unit: UInt16) -> Bool {
        unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D
    }

    private static func isWordUnit(_ unit: UInt16) -> Bool {
        (0x30...0x39).contains(unit) || (0x41...0x5A).contains(unit) || (0x61...0x7A).contains(unit)
            || unit == 0x5F || unit == 0x2D || unit >= 0x80
    }

    private static func isDigit(_ unit: UInt16?) -> Bool {
        guard let unit else { return false }
        return (0x30...0x39).contains(unit)
    }

    /// Al empezar una sentencia: ¿llega antes un `{` (selector) que un `;` o `}` (declaración)?
    private func statementOpensBlock() -> Bool {
        var position = index
        while position < units.count {
            switch units[position] {
            case 0x7B: return true
            case 0x3B, 0x7D: return false
            default: position += 1
            }
        }
        return false
    }

    mutating func run() -> [SyntaxHighlighter.Token] {
        var depth = 0
        var context = Context.selector
        while index < units.count {
            let unit = units[index]
            if matches("/*") {
                let start = index
                index += 2
                while index < units.count, !matches("*/") { index += 1 }
                index = min(index + 2, units.count)
                add(start, .comment)
                continue
            }
            if matches("//"), context != .value || index == 0 || Self.isSpace(units[index - 1]) {
                let start = index
                while index < units.count, units[index] != 0x0A { index += 1 }
                add(start, .comment)
                continue
            }
            if Self.isSpace(unit) { index += 1; continue }
            switch unit {
            case 0x7B: // {
                depth += 1
                index += 1
                context = statementOpensBlock() ? .selector : .property
                continue
            case 0x7D: // }
                depth = max(0, depth - 1)
                index += 1
                context = depth == 0 || statementOpensBlock() ? .selector : .property
                continue
            case 0x3B: // ;
                index += 1
                context = depth == 0 || statementOpensBlock() ? .selector : .property
                continue
            default:
                break
            }
            if unit == 0x22 || unit == 0x27 {
                let start = index
                index += 1
                while let next = at(0), next != unit, next != 0x0A {
                    index += next == 0x5C ? 2 : 1
                }
                index = min(index + 1, units.count)
                add(start, .string)
                continue
            }
            if unit == 0x40 { // @media, @import
                let start = index
                index += 1
                while let next = at(0), Self.isWordUnit(next) { index += 1 }
                add(start, .keyword)
                context = .atRule
                continue
            }
            switch context {
            case .selector:
                let start = index
                while let next = at(0), !Self.isSpace(next), next != 0x2C, next != 0x7B, next != 0x7D, next != 0x3B,
                      !matches("/*") {
                    index += 1
                }
                if index == start { index += 1 } else { add(start, .tag) }
            case .property, .atRule:
                if unit == 0x3A { // :
                    index += 1
                    if context == .property { context = .value }
                } else if Self.isWordUnit(unit), !Self.isDigit(unit) {
                    let start = index
                    while let next = at(0), Self.isWordUnit(next) { index += 1 }
                    var look = index
                    while look < units.count, Self.isSpace(units[look]) { look += 1 }
                    if look < units.count, units[look] == 0x3A { add(start, .attribute) }
                } else {
                    value(unit)
                }
            case .value:
                value(unit)
            }
        }
        return tokens
    }

    /// Un trozo de valor: números con unidad, colores `#fff`, `!important`; lo demás sin color.
    private mutating func value(_ unit: UInt16) {
        let start = index
        let startsNumber = Self.isDigit(unit)
            || ((unit == 0x2E || unit == 0x2D) && Self.isDigit(at(1)))
            || (unit == 0x23 && at(1).map(Self.isWordUnit) == true)
        if startsNumber {
            index += 1
            while let next = at(0), Self.isWordUnit(next) || next == 0x2E || next == 0x25 { index += 1 }
            add(start, .number)
        } else if unit == 0x21 {
            index += 1
            while let next = at(0), Self.isWordUnit(next) { index += 1 }
            add(start, .keyword)
        } else if Self.isWordUnit(unit) {
            while let next = at(0), Self.isWordUnit(next) { index += 1 }
        } else {
            index += 1
        }
    }

    private mutating func add(_ start: Int, _ kind: SyntaxHighlighter.TokenKind) {
        guard index > start else { return }
        tokens.append(.init(range: start..<index, kind: kind))
    }
}
