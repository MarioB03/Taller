import AppKit
import SwiftUI
import TallerCore

/// El texto de un fichero en el visor: una `NSTextView` de solo lectura, con números de línea,
/// la línea pedida resaltada y centrada, colores de sintaxis, selección de varias líneas y la
/// barra de buscar de macOS (⌘F con el foco en el texto). Esc cierra el visor.
///
/// Con `markdown` el fichero se pinta con formato (títulos, listas, código) y sin números.
struct FileTextView: NSViewRepresentable {
    let lines: [String]
    let target: Int?
    let language: SyntaxHighlighter.Language?
    let markdown: Bool
    /// Qué fichero es: si cambia, se empieza arriba (o en `target`); si no, al recargar se conserva
    /// el desplazamiento.
    let identity: FileLocation?
    let onEscape: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = ViewerTextView(usingTextLayoutManager: false)
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.allowsUndo = false
        textView.drawsBackground = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.layoutManager?.allowsNonContiguousLayout = true
        scrollView.documentView = textView

        let ruler = LineNumberRuler(textView: textView, scrollView: scrollView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true

        context.coordinator.update(self, scrollView: scrollView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.update(self, scrollView: scrollView)
    }

    @MainActor
    final class Coordinator {
        private var shown: (identity: FileLocation?, lines: [String], markdown: Bool, target: Int?)?

        func update(_ view: FileTextView, scrollView: NSScrollView) {
            guard let textView = scrollView.documentView as? ViewerTextView else { return }
            textView.onEscape = view.onEscape
            if let shown, shown.identity == view.identity, shown.lines == view.lines,
               shown.markdown == view.markdown, shown.target == view.target {
                return
            }
            let sameFile = shown?.identity == view.identity && shown?.markdown == view.markdown
            let keptOrigin = scrollView.contentView.bounds.origin
            shown = (view.identity, view.lines, view.markdown, view.target)

            configureWrapping(markdown: view.markdown, textView: textView, scrollView: scrollView)
            let ruler = scrollView.verticalRulerView as? LineNumberRuler
            if view.markdown {
                textView.textStorage?.setAttributedString(MarkdownRenderer.render(view.lines.joined(separator: "\n")))
                textView.targetRange = nil
                scrollView.rulersVisible = false
            } else {
                let (text, lineStarts) = Self.code(view.lines, language: view.language)
                textView.textStorage?.setAttributedString(text)
                ruler?.lineStarts = lineStarts
                scrollView.rulersVisible = true
                textView.targetRange = view.target.flatMap { line in
                    guard line >= 1, line <= lineStarts.count else { return nil }
                    let start = lineStarts[line - 1]
                    let end = line < lineStarts.count ? lineStarts[line] - 1 : text.length
                    return NSRange(location: start, length: max(0, end - start))
                }
            }
            ruler?.needsDisplay = true
            textView.needsDisplay = true

            if sameFile {
                // Recarga del mismo fichero (Claude lo ha editado): se queda donde estaba. La línea
                // pedida va en `identity`, así que otra línea es otro "fichero" y sí salta.
                scrollView.contentView.scroll(to: keptOrigin)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            } else if let range = textView.targetRange {
                // Tras maquetar: antes no se sabe dónde cae la línea.
                DispatchQueue.main.async { textView.center(range) }
            } else {
                scrollView.contentView.scroll(to: .zero)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }

        private func configureWrapping(markdown: Bool, textView: NSTextView, scrollView: NSScrollView) {
            guard let container = textView.textContainer else { return }
            if markdown {
                // Con formato el texto se ajusta al ancho del panel.
                textView.isHorizontallyResizable = false
                container.widthTracksTextView = true
                textView.frame.size.width = scrollView.contentSize.width
            } else {
                // El código no se parte: se desplaza en horizontal.
                textView.isHorizontallyResizable = true
                container.widthTracksTextView = false
                container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            }
        }

        /// El texto con sus colores, y dónde empieza cada línea (en UTF-16).
        private static func code(_ lines: [String], language: SyntaxHighlighter.Language?) -> (NSAttributedString, [Int]) {
            var lineStarts: [Int] = []
            lineStarts.reserveCapacity(lines.count)
            var offset = 0
            let shown = lines.map { line -> String in
                let display = FilePreview.displayLine(line)
                lineStarts.append(offset)
                offset += display.utf16.count + 1
                return display
            }
            let text = shown.joined(separator: "\n")
            let attributed = NSMutableAttributedString(string: text, attributes: [
                .font: Theme.monoNSFont(12),
                .foregroundColor: NSColor(dark: 0xE8E9EB, light: 0x1C1D20),
            ])
            if let language {
                for token in SyntaxHighlighter.tokens(in: text, language: language) {
                    let range = NSRange(location: token.range.lowerBound, length: token.range.count)
                    attributed.addAttribute(.foregroundColor, value: SyntaxColors.color(token.kind), range: range)
                }
            }
            return (attributed, lineStarts)
        }
    }
}

/// Colores de sintaxis, con variante clara y oscura.
private enum SyntaxColors {
    static func color(_ kind: SyntaxHighlighter.TokenKind) -> NSColor {
        switch kind {
        case .keyword: NSColor(dark: 0xC792EA, light: 0x9B2393)
        case .string: NSColor(dark: 0xE6A673, light: 0xC41A16)
        case .comment: NSColor(dark: 0x7D8088, light: 0x6F727A)
        case .number: NSColor(dark: 0x8FB4FF, light: 0x1C00CF)
        }
    }
}

/// La `NSTextView` del visor: pinta la franja de la línea pedida a todo el ancho, cierra el visor
/// con Esc y atiende ⌘F/⌘G cuando tiene el foco (el menú los manda aquí, ver `AppActions.openFind`).
final class ViewerTextView: NSTextView {
    var targetRange: NSRange?
    var onEscape: (() -> Void)?

    /// La del visor si tiene el teclado en la ventana activa.
    static var focused: ViewerTextView? {
        NSApp.keyWindow?.firstResponder as? ViewerTextView
    }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    func perform(_ action: NSTextFinder.Action) {
        let item = NSMenuItem()
        item.tag = action.rawValue
        performTextFinderAction(item)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard let range = targetRange, let band = lineRect(for: range) else { return }
        NSColor(dark: 0xFFFFFF, light: 0x000000).withAlphaComponent(0.09).setFill()
        NSRect(x: 0, y: band.minY, width: bounds.width, height: band.height).fill()
    }

    /// El rectángulo (en coordenadas de la vista) de las líneas que ocupa `range`.
    func lineRect(for range: NSRange) -> NSRect? {
        guard let layoutManager, let textContainer, range.location <= (textStorage?.length ?? 0) else { return nil }
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        var rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
        if range.length == 0 {
            rect = layoutManager.lineFragmentRect(forGlyphAt: min(glyphs.location, max(0, layoutManager.numberOfGlyphs - 1)),
                                                  effectiveRange: nil)
        }
        rect.origin.y += textContainerOrigin.y
        return rect
    }

    func center(_ range: NSRange) {
        guard let rect = lineRect(for: range), let clip = enclosingScrollView?.contentView else { return }
        let y = max(0, rect.midY - clip.bounds.height / 2)
        clip.scroll(to: NSPoint(x: 0, y: y))
        enclosingScrollView?.reflectScrolledClipView(clip)
        setSelectedRange(NSRange(location: range.location, length: 0))
    }
}

/// Números de línea a la izquierda del texto. Solo pinta los de las líneas visibles.
final class LineNumberRuler: NSRulerView {
    private weak var textView: NSTextView?
    /// Dónde empieza cada línea, en UTF-16.
    var lineStarts: [Int] = [] {
        didSet { ruleThickness = CGFloat(String(max(lineStarts.count, 1)).count) * 7.5 + 18 }
    }

    init(textView: NSTextView, scrollView: NSScrollView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 30
        NotificationCenter.default.addObserver(
            self, selector: #selector(redraw), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
        scrollView.contentView.postsBoundsChangedNotifications = true
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    @objc private func redraw() { needsDisplay = true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView, let layoutManager = textView.layoutManager, let container = textView.textContainer,
              !lineStarts.isEmpty else { return }
        let length = textView.textStorage?.length ?? 0
        let visible = textView.visibleRect
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: container)
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        // Primera línea visible: la última que empieza antes del primer carácter visible.
        var low = 0, high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= characters.location { low = mid } else { high = mid - 1 }
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: Theme.monoNSFont(11),
            .foregroundColor: NSColor(dark: 0x7D8088, light: 0x6F727A),
        ]
        var line = low
        while line < lineStarts.count, lineStarts[line] <= NSMaxRange(characters) {
            let start = lineStarts[line]
            let fragment: NSRect
            if start >= length {
                fragment = layoutManager.extraLineFragmentRect
            } else {
                let glyph = layoutManager.glyphIndexForCharacter(at: start)
                fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            }
            let y = convert(NSPoint(x: 0, y: fragment.minY + textView.textContainerOrigin.y), from: textView).y
            let label = NSAttributedString(string: String(line + 1), attributes: attributes)
            let size = label.size()
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: y + (fragment.height - size.height) / 2))
            line += 1
        }
    }
}

/// Markdown con formato para el visor: títulos, énfasis, código, listas y citas. Lo que no
/// entiende (tablas, imágenes) queda como texto.
enum MarkdownRenderer {
    static func render(_ source: String) -> NSAttributedString {
        let body = NSFont.systemFont(ofSize: 13)
        let textColor = NSColor(dark: 0xE8E9EB, light: 0x1C1D20)
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let parsed = try? AttributedString(markdown: source, options: options) else {
            return NSAttributedString(string: source, attributes: [.font: body, .foregroundColor: textColor])
        }
        let result = NSMutableAttributedString()
        var lastBlock: Int?
        var lastListItem: Int?
        for run in parsed.runs {
            let components = run.presentationIntent?.components ?? []
            let block = components.first?.identity
            var font = body
            var color = textColor
            var paragraph = NSMutableParagraphStyle()
            paragraph.paragraphSpacing = 2
            var prefix = ""
            var listDepth = 0
            var isCode = false
            for component in components {
                switch component.kind {
                case .header(let level):
                    let sizes: [CGFloat] = [22, 18, 15.5, 14, 13, 13]
                    font = .boldSystemFont(ofSize: sizes[min(max(level, 1), 6) - 1])
                case .codeBlock:
                    isCode = true
                case .blockQuote:
                    color = NSColor(dark: 0x9DA0A7, light: 0x575A61)
                case .listItem(let ordinal):
                    listDepth += 1
                    if component.identity != lastListItem, block != lastBlock {
                        let ordered = components.contains { if case .orderedList = $0.kind { true } else { false } }
                        prefix = ordered ? "\(ordinal). " : "• "
                        lastListItem = component.identity
                    }
                default:
                    break
                }
            }
            if listDepth > 0 {
                paragraph = NSMutableParagraphStyle()
                paragraph.headIndent = CGFloat(listDepth) * 18
                paragraph.firstLineHeadIndent = CGFloat(listDepth) * 18 - 12
            }
            if let lastBlock, block != lastBlock {
                result.append(NSAttributedString(string: listDepth > 0 ? "\n" : "\n\n"))
            }
            lastBlock = block

            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
            if let inline = run.inlinePresentationIntent {
                if inline.contains(.code) || isCode {
                    attributes[.font] = Theme.monoNSFont(12)
                    attributes[.backgroundColor] = NSColor(dark: 0xFFFFFF, light: 0x000000).withAlphaComponent(0.06)
                } else {
                    var traits: NSFontDescriptor.SymbolicTraits = []
                    if inline.contains(.stronglyEmphasized) { traits.insert(.bold) }
                    if inline.contains(.emphasized) { traits.insert(.italic) }
                    if !traits.isEmpty {
                        let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(traits))
                        attributes[.font] = NSFont(descriptor: descriptor, size: font.pointSize) ?? font
                    }
                    if inline.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
                }
            } else if isCode {
                attributes[.font] = Theme.monoNSFont(12)
                attributes[.backgroundColor] = NSColor(dark: 0xFFFFFF, light: 0x000000).withAlphaComponent(0.06)
            }
            if let link = run.link { attributes[.link] = link }
            if !prefix.isEmpty { result.append(NSAttributedString(string: prefix, attributes: attributes)) }
            result.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: attributes))
        }
        return result
    }
}
