import SwiftUI
import UIKit

// MARK: - LaTeX -> Clean Readable Unicode Math Converter

enum MobileMathFormatter {
    static func format(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip outer math delimiters if present
        if s.hasPrefix("\\[") && s.hasSuffix("\\]") {
            s = String(s.dropFirst(2).dropLast(2))
        } else if s.hasPrefix("$$") && s.hasSuffix("$$") {
            s = String(s.dropFirst(2).dropLast(2))
        } else if s.hasPrefix("\\(") && s.hasSuffix("\\)") {
            s = String(s.dropFirst(2).dropLast(2))
        } else if s.hasPrefix("$") && s.hasSuffix("$") && s.count >= 2 {
            s = String(s.dropFirst().dropLast())
        }

        // Convert \frac{a}{b} and \dfrac{a}{b} and \tfrac{a}{b} (handles nested braces cleanly)
        s = replaceTwoArgCommand(s, commands: ["\\dfrac", "\\tfrac", "\\frac"]) { num, den in
            let n = format(num)
            let d = format(den)
            let nWrap = needsParens(n) ? "(\(n))" : n
            let dWrap = needsParens(d) ? "(\(d))" : d
            return "\(nWrap) / \(dWrap)"
        }

        // Convert \sqrt{x}
        s = replaceOneArgCommand(s, commands: ["\\sqrt"]) { inner in
            let clean = format(inner)
            return clean.count <= 2 ? "√\(clean)" : "√(\(clean))"
        }

        // Convert \text{...}, \mathrm{...}, \mathbf{...}, \operatorname{...}
        s = replaceOneArgCommand(s, commands: ["\\text", "\\mathrm", "\\mathbf", "\\mathit", "\\operatorname"]) { inner in
            inner
        }

        // Convert \bar{x}, \overline{x}, \vec{x}, \hat{x}
        s = replaceOneArgCommand(s, commands: ["\\bar", "\\overline"]) { inner in
            inner.count == 1 ? "\(inner)\u{0304}" : "mean(\(inner))"
        }
        s = replaceOneArgCommand(s, commands: ["\\vec"]) { inner in
            inner.count == 1 ? "\(inner)\u{20D7}" : "vec(\(inner))"
        }
        s = replaceOneArgCommand(s, commands: ["\\hat"]) { inner in
            inner.count == 1 ? "\(inner)\u{0302}" : "\(inner)^"
        }

        // Strip sizing directives
        let stripTokens = ["\\bigl", "\\bigr", "\\Bigl", "\\Bigr", "\\biggl", "\\biggr", "\\left", "\\right", "\\displaystyle", "\\limits"]
        for tok in stripTokens {
            s = s.replacingOccurrences(of: tok, with: "")
        }

        // Symbol replacements (longer keys first to avoid partial matches)
        let symbols: [(String, String)] = [
            ("\\leftrightarrow", "↔"),
            ("\\Leftrightarrow", "⇔"),
            ("\\rightarrow", "→"),
            ("\\Rightarrow", "⇒"),
            ("\\leftarrow", "←"),
            ("\\Leftarrow", "⇐"),
            ("\\varepsilon", "ε"),
            ("\\vartheta", "θ"),
            ("\\varphi", "φ"),
            ("\\varrho", "ρ"),
            ("\\partial", "∂"),
            ("\\approx", "≈"),
            ("\\propto", "∝"),
            ("\\forall", "∀"),
            ("\\exists", "∃"),
            ("\\subset", "⊂"),
            ("\\supset", "⊃"),
            ("\\lambda", "λ"),
            ("\\Lambda", "Λ"),
            ("\\infty", "∞"),
            ("\\nabla", "∇"),
            ("\\times", "×"),
            ("\\equiv", "≡"),
            ("\\notin", "∉"),
            ("\\alpha", "α"),
            ("\\gamma", "γ"),
            ("\\Gamma", "Γ"),
            ("\\delta", "δ"),
            ("\\Delta", "Δ"),
            ("\\theta", "θ"),
            ("\\Theta", "Θ"),
            ("\\kappa", "κ"),
            ("\\sigma", "σ"),
            ("\\Sigma", "Σ"),
            ("\\omega", "ω"),
            ("\\Omega", "Ω"),
            ("\\upsilon", "υ"),
            ("\\quad", "  "),
            ("\\qquad", "    "),
            ("\\cdot", "·"),
            ("\\beta", "β"),
            ("\\zeta", "ζ"),
            ("\\iota", "ι"),
            ("\\prod", "∏"),
            ("\\oint", "∮"),
            ("\\sqrt", "√"),
            ("\\perp", "⊥"),
            ("\\angle", "∠"),
            ("\\circ", "°"),
            ("\\neq", "≠"),
            ("\\leq", "≤"),
            ("\\geq", "≥"),
            ("\\sum", "∑"),
            ("\\int", "∫"),
            ("\\rho", "ρ"),
            ("\\tau", "τ"),
            ("\\phi", "φ"),
            ("\\Phi", "Φ"),
            ("\\chi", "χ"),
            ("\\psi", "ψ"),
            ("\\Psi", "Ψ"),
            ("\\eta", "η"),
            ("\\cup", "∪"),
            ("\\cap", "∩"),
            ("\\div", "÷"),
            ("\\pm", "±"),
            ("\\mp", "∓"),
            ("\\le", "≤"),
            ("\\ge", "≥"),
            ("\\ne", "≠"),
            ("\\to", "→"),
            ("\\in", "∈"),
            ("\\pi", "π"),
            ("\\Pi", "Π"),
            ("\\mu", "μ"),
            ("\\nu", "ν"),
            ("\\xi", "ξ"),
            ("\\Xi", "Ξ"),
            ("\\,", " "),
            ("\\;", " "),
            ("\\:", " "),
            ("\\!", ""),
            ("\\ ", " "),
            ("\\\\", "\n")
        ]

        for (k, v) in symbols {
            s = s.replacingOccurrences(of: k, with: v)
        }

        // Convert ^{...} and ^x to Unicode superscripts when representable
        s = replaceSuperscripts(s)
        s = replaceSubscripts(s)

        // Clean leftover lone braces used only for grouping
        s = s.replacingOccurrences(of: "{", with: "")
            .replacingOccurrences(of: "}", with: "")

        // Collapse excessive spaces
        while s.contains("   ") {
            s = s.replacingOccurrences(of: "   ", with: "  ")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatInlineMathInText(_ text: String) -> String {
        var result = text

        // 1. Replace \( ... \)
        result = replaceDelimited(result, open: "\\(", close: "\\)") { inner in
            format(inner)
        }

        // 2. Replace $ ... $ (single-line inline math, avoiding currency like $10)
        result = replaceInlineDollars(result)

        // 3. Replace parenthesized raw LaTeX like (m = \rho V) or (n_m = \dfrac{N_A}{M})
        if result.contains("\\") {
            result = replaceParenthesizedLatex(result)
        }

        return result
    }

    private static func needsParens(_ s: String) -> Bool {
        if s.isEmpty { return false }
        if s.hasPrefix("(") && s.hasSuffix(")") { return false }
        return s.contains(" + ") || s.contains(" - ") || s.contains(" − ") || s.contains(" ± ") || s.contains(" / ")
    }

    private static func replaceOneArgCommand(_ input: String, commands: [String], transform: (String) -> String) -> String {
        var out = input
        for cmd in commands {
            var searchStart = out.startIndex
            while let range = out.range(of: cmd, range: searchStart..<out.endIndex) {
                var cursor = range.upperBound
                while cursor < out.endIndex && out[cursor] == " " {
                    cursor = out.index(after: cursor)
                }
                guard cursor < out.endIndex, out[cursor] == "{" else {
                    searchStart = range.upperBound
                    continue
                }
                if let closeIdx = findMatchingBrace(in: out, openBrace: cursor) {
                    let innerStart = out.index(after: cursor)
                    let inner = String(out[innerStart..<closeIdx])
                    let replacement = transform(inner)
                    let endIdx = out.index(after: closeIdx)
                    out.replaceSubrange(range.lowerBound..<endIdx, with: replacement)
                    searchStart = out.index(range.lowerBound, offsetBy: replacement.count, limitedBy: out.endIndex) ?? out.endIndex
                } else {
                    searchStart = range.upperBound
                }
            }
        }
        return out
    }

    private static func replaceTwoArgCommand(_ input: String, commands: [String], transform: (String, String) -> String) -> String {
        var out = input
        for cmd in commands {
            var searchStart = out.startIndex
            while let range = out.range(of: cmd, range: searchStart..<out.endIndex) {
                var c1 = range.upperBound
                while c1 < out.endIndex && out[c1] == " " { c1 = out.index(after: c1) }
                guard c1 < out.endIndex, out[c1] == "{",
                      let close1 = findMatchingBrace(in: out, openBrace: c1) else {
                    searchStart = range.upperBound
                    continue
                }
                var c2 = out.index(after: close1)
                while c2 < out.endIndex && out[c2] == " " { c2 = out.index(after: c2) }
                guard c2 < out.endIndex, out[c2] == "{",
                      let close2 = findMatchingBrace(in: out, openBrace: c2) else {
                    searchStart = range.upperBound
                    continue
                }
                let arg1 = String(out[out.index(after: c1)..<close1])
                let arg2 = String(out[out.index(after: c2)..<close2])
                let replacement = transform(arg1, arg2)
                let endIdx = out.index(after: close2)
                out.replaceSubrange(range.lowerBound..<endIdx, with: replacement)
                searchStart = out.index(range.lowerBound, offsetBy: replacement.count, limitedBy: out.endIndex) ?? out.endIndex
            }
        }
        return out
    }

    private static func findMatchingBrace(in str: String, openBrace: String.Index) -> String.Index? {
        var depth = 0
        var idx = openBrace
        while idx < str.endIndex {
            let ch = str[idx]
            if ch == "{" { depth += 1 }
            else if ch == "}" {
                depth -= 1
                if depth == 0 { return idx }
            }
            idx = str.index(after: idx)
        }
        return nil
    }

    private static let superMap: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
        "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "=": "⁼", "(": "⁽", ")": "⁾",
        "n": "ⁿ", "i": "ⁱ"
    ]

    private static let subMap: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄",
        "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "=": "₌", "(": "₍", ")": "₎",
        "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ",
        "k": "ₖ", "l": "ₗ", "m": "ₘ", "n": "ₙ", "o": "ₒ",
        "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ",
        "v": "ᵥ", "x": "ₓ"
    ]

    private static func convertMapped(_ str: String, map: [Character: Character]) -> String? {
        var out = ""
        for ch in str {
            guard let m = map[ch] else { return nil }
            out.append(m)
        }
        return out
    }

    private static func replaceSuperscripts(_ input: String) -> String {
        var out = input
        var idx = out.startIndex
        while idx < out.endIndex {
            if out[idx] == "^" {
                let next = out.index(after: idx)
                guard next < out.endIndex else { break }
                if out[next] == "{", let close = findMatchingBrace(in: out, openBrace: next) {
                    let inner = String(out[out.index(after: next)..<close])
                    if let mapped = convertMapped(inner, map: superMap) {
                        out.replaceSubrange(idx...close, with: mapped)
                        idx = out.index(idx, offsetBy: mapped.count, limitedBy: out.endIndex) ?? out.endIndex
                        continue
                    }
                } else if let mapped = superMap[out[next]] {
                    let rep = String(mapped)
                    out.replaceSubrange(idx...next, with: rep)
                    idx = out.index(idx, offsetBy: rep.count, limitedBy: out.endIndex) ?? out.endIndex
                    continue
                }
            }
            idx = out.index(after: idx)
        }
        return out
    }

    private static func replaceSubscripts(_ input: String) -> String {
        var out = input
        var idx = out.startIndex
        while idx < out.endIndex {
            if out[idx] == "_" {
                let next = out.index(after: idx)
                guard next < out.endIndex else { break }
                if out[next] == "{", let close = findMatchingBrace(in: out, openBrace: next) {
                    let inner = String(out[out.index(after: next)..<close])
                    if let mapped = convertMapped(inner, map: subMap) {
                        out.replaceSubrange(idx...close, with: mapped)
                        idx = out.index(idx, offsetBy: mapped.count, limitedBy: out.endIndex) ?? out.endIndex
                        continue
                    }
                } else if let mapped = subMap[out[next]] {
                    let rep = String(mapped)
                    out.replaceSubrange(idx...next, with: rep)
                    idx = out.index(idx, offsetBy: rep.count, limitedBy: out.endIndex) ?? out.endIndex
                    continue
                }
            }
            idx = out.index(after: idx)
        }
        return out
    }

    private static func replaceDelimited(_ input: String, open: String, close: String, transform: (String) -> String) -> String {
        var out = input
        var search = out.startIndex
        while let oRange = out.range(of: open, range: search..<out.endIndex),
              let cRange = out.range(of: close, range: oRange.upperBound..<out.endIndex) {
            let inner = String(out[oRange.upperBound..<cRange.lowerBound])
            let rep = transform(inner)
            out.replaceSubrange(oRange.lowerBound..<cRange.upperBound, with: rep)
            search = out.index(oRange.lowerBound, offsetBy: rep.count, limitedBy: out.endIndex) ?? out.endIndex
        }
        return out
    }

    private static func replaceInlineDollars(_ input: String) -> String {
        guard input.contains("$") else { return input }
        var out = ""
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            if chars[i] == "$" && (i + 1 < chars.count && chars[i + 1] != "$" && chars[i + 1] != " ") {
                if let end = ((i + 1)..<chars.count).first(where: { chars[$0] == "$" && chars[$0 - 1] != "\\" }) {
                    let inner = String(chars[(i + 1)..<end])
                    let looksMath = inner.contains("\\") || inner.contains("_") || inner.contains("^") || inner.contains("=")
                    if !inner.isEmpty && !inner.contains("\n") && looksMath {
                        out += format(inner)
                        i = end + 1
                        continue
                    }
                }
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }

    private static func replaceParenthesizedLatex(_ input: String) -> String {
        var out = ""
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            if chars[i] == "(" {
                var depth = 0
                var j = i
                var foundEnd: Int? = nil
                while j < chars.count {
                    if chars[j] == "(" { depth += 1 }
                    else if chars[j] == ")" {
                        depth -= 1
                        if depth == 0 {
                            foundEnd = j
                            break
                        }
                    }
                    if chars[j] == "\n" { break }
                    j += 1
                }
                if let end = foundEnd {
                    let inner = String(chars[(i + 1)..<end])
                    if inner.contains("\\") {
                        out += format(inner)
                        i = end + 1
                        continue
                    }
                }
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }
}

// MARK: - Rich Block Markdown + Math + Table Parser

enum MobileRichBlock: Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case divider(id: Int)
    case bullet(id: Int, marker: String, text: String)
    case code(id: Int, language: String, code: String)
    case math(id: Int, formula: String)
    case table(id: Int, headers: [String], rows: [[String]])

    var id: Int {
        switch self {
        case .heading(let id, _, _): return id
        case .paragraph(let id, _): return id
        case .divider(let id): return id
        case .bullet(let id, _, _): return id
        case .code(let id, _, _): return id
        case .math(let id, _): return id
        case .table(let id, _, _): return id
        }
    }
}

enum MobileRichParser {
    static func parse(_ raw: String) -> [MobileRichBlock] {
        let lines = raw.components(separatedBy: "\n")
        var blocks: [MobileRichBlock] = []
        var nextId = 0
        var i = 0
        var paraBuf: [String] = []

        func flushParagraph() {
            let joined = paraBuf.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty {
                blocks.append(.paragraph(id: nextId, text: joined))
                nextId += 1
            }
            paraBuf.removeAll()
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // 1. Fenced code block ```
            if trimmed.hasPrefix("```") {
                flushParagraph()
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(.code(id: nextId, language: lang, code: codeLines.joined(separator: "\n")))
                nextId += 1
                continue
            }

            // 2. Display math block: \[ ... \], $$ ... $$, or standalone [ ... ]
            if trimmed == "\\[" || trimmed == "$$" || trimmed == "[" {
                let closeMarker = trimmed == "\\[" ? "\\]" : (trimmed == "$$" ? "$$" : "]")
                var j = i + 1
                var mathLines: [String] = []
                var closed = false
                while j < lines.count {
                    let t = lines[j].trimmingCharacters(in: .whitespaces)
                    if t == closeMarker {
                        closed = true
                        j += 1
                        break
                    }
                    mathLines.append(lines[j])
                    j += 1
                }
                let combined = mathLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if closed && !combined.isEmpty {
                    flushParagraph()
                    blocks.append(.math(id: nextId, formula: combined))
                    nextId += 1
                    i = j
                    continue
                }
            }

            // Single-line display math \[...\] or $$...$$
            if (trimmed.hasPrefix("\\[") && trimmed.hasSuffix("\\]") && trimmed.count > 4) ||
                (trimmed.hasPrefix("$$") && trimmed.hasSuffix("$$") && trimmed.count > 4) {
                flushParagraph()
                blocks.append(.math(id: nextId, formula: trimmed))
                nextId += 1
                i += 1
                continue
            }

            // 3. Horizontal rule --- / ***
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.divider(id: nextId))
                nextId += 1
                i += 1
                continue
            }

            // 4. Headings # / ## / ### / ####
            if let heading = parseHeading(trimmed) {
                flushParagraph()
                blocks.append(.heading(id: nextId, level: heading.level, text: heading.text))
                nextId += 1
                i += 1
                continue
            }

            // 5. Markdown table (header line + |---| separator line)
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flushParagraph()
                let headers = splitTableRow(trimmed)
                var rows: [[String]] = []
                i += 2
                while i < lines.count {
                    let rowTrim = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrim.isEmpty || !rowTrim.contains("|") { break }
                    rows.append(splitTableRow(rowTrim))
                    i += 1
                }
                blocks.append(.table(id: nextId, headers: headers, rows: rows))
                nextId += 1
                continue
            }

            // 6. Bullet / numbered list item
            if let bullet = parseListItem(trimmed) {
                flushParagraph()
                blocks.append(.bullet(id: nextId, marker: bullet.marker, text: bullet.text))
                nextId += 1
                i += 1
                continue
            }

            // 7. Blank line flushes paragraph
            if trimmed.isEmpty {
                flushParagraph()
                i += 1
                continue
            }

            paraBuf.append(line)
            i += 1
        }

        flushParagraph()
        return blocks
    }

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        var hashes = 0
        for ch in line {
            if ch == "#" { hashes += 1 } else { break }
        }
        guard hashes >= 1 && hashes <= 4 else { return nil }
        let rest = String(line.dropFirst(hashes))
        guard rest.hasPrefix(" ") else { return nil }
        return (hashes, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func parseListItem(_ line: String) -> (marker: String, text: String)? {
        if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
            return ("•", String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces))
        }
        if let dot = line.firstIndex(of: ".") {
            let numPart = String(line[..<dot])
            let afterDot = line.index(after: dot)
            if !numPart.isEmpty && numPart.count <= 3 && numPart.allSatisfy(\.isNumber),
               afterDot < line.endIndex, line[afterDot] == " " {
                let text = String(line[line.index(after: afterDot)...]).trimmingCharacters(in: .whitespaces)
                return ("\(numPart).", text)
            }
        }
        return nil
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("-") && t.contains("|") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: ")
        return t.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

// MARK: - SwiftUI Rich Message Renderer

struct MobileRichMarkdownView: View {
    let rawText: String
    let fontSizeKey: String
    let oled: Bool

    private var bodyFont: Font {
        switch fontSizeKey {
        case "sm": return .system(size: 14)
        case "lg": return .system(size: 18)
        default: return .system(size: 16)
        }
    }

    private var codeFont: Font {
        switch fontSizeKey {
        case "sm": return .system(size: 11.5, design: .monospaced)
        case "lg": return .system(size: 14.5, design: .monospaced)
        default: return .system(size: 13, design: .monospaced)
        }
    }

    private var panelBg: Color {
        oled ? Color(red: 0.04, green: 0.04, blue: 0.05) : Color(red: 0.085, green: 0.085, blue: 0.105)
    }

    private var elevatedBg: Color {
        oled ? Color(red: 0.08, green: 0.08, blue: 0.095) : Color(red: 0.12, green: 0.12, blue: 0.145)
    }

    private var borderColor: Color {
        Color.white.opacity(0.14)
    }

    var body: some View {
        let blocks = MobileRichParser.parse(rawText)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let text):
                    inlineMarkdownText(MobileMathFormatter.formatInlineMathInText(text))
                        .font(headingFont(level))
                        .foregroundColor(.white)
                        .padding(.top, level <= 2 ? 6 : 3)
                        .textSelection(.enabled)

                case .paragraph(_, let text):
                    inlineMarkdownText(MobileMathFormatter.formatInlineMathInText(text))
                        .font(bodyFont)
                        .foregroundColor(.white.opacity(0.95))
                        .textSelection(.enabled)

                case .divider:
                    Divider()
                        .background(borderColor)
                        .padding(.vertical, 4)

                case .bullet(_, let marker, let text):
                    HStack(alignment: .top, spacing: 8) {
                        Text(marker)
                            .font(bodyFont.weight(.semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .frame(minWidth: marker == "•" ? 10 : 20, alignment: .trailing)
                        inlineMarkdownText(MobileMathFormatter.formatInlineMathInText(text))
                            .font(bodyFont)
                            .foregroundColor(.white.opacity(0.95))
                            .textSelection(.enabled)
                    }

                case .math(_, let formula):
                    let pretty = MobileMathFormatter.format(formula)
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(pretty)
                            .font(.system(size: fontSizeKey == "lg" ? 18 : 16, weight: .medium, design: .serif))
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(panelBg)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(borderColor, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                case .table(_, let headers, let rows):
                    ScrollView(.horizontal, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(Array(headers.enumerated()), id: \.offset) { _, h in
                                    inlineMarkdownText(MobileMathFormatter.formatInlineMathInText(h))
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .frame(minWidth: 96, alignment: .leading)
                                }
                            }
                            .background(elevatedBg)

                            ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                                Divider().background(borderColor)
                                HStack(spacing: 0) {
                                    ForEach(0..<max(headers.count, row.count), id: \.self) { cIdx in
                                        let cell = cIdx < row.count ? row[cIdx] : ""
                                        inlineMarkdownText(MobileMathFormatter.formatInlineMathInText(cell))
                                            .font(.caption)
                                            .foregroundColor(.white.opacity(0.9))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .frame(minWidth: 96, alignment: .leading)
                                            .textSelection(.enabled)
                                    }
                                }
                                .background(rIdx % 2 == 1 ? Color.white.opacity(0.02) : Color.clear)
                            }
                        }
                    }
                    .background(panelBg)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(borderColor, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                case .code(_, let lang, let code):
                    MobileRichCodeCard(language: lang, code: code, codeFont: codeFont, panelBg: panelBg, headerBg: elevatedBg, border: borderColor)
                }
            }
        }
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .title3.weight(.bold)
        case 2: return .headline.weight(.bold)
        default: return .subheadline.weight(.bold)
        }
    }

    @ViewBuilder
    private func inlineMarkdownText(_ raw: String) -> some View {
        if let attr = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attr)
        } else {
            Text(raw)
        }
    }
}

private struct MobileRichCodeCard: View {
    let language: String
    let code: String
    let codeFont: Font
    let panelBg: Color
    let headerBg: Color
    let border: Color

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language)
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { copied = false }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Скопировано" : "Копировать")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(copied ? .green : .white.opacity(0.85))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(headerBg)

            Divider().background(border)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(codeFont)
                    .foregroundColor(.white.opacity(0.94))
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(panelBg)
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}
