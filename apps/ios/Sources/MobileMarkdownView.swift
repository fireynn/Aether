import SwiftUI
import UIKit
import WebKit

// MARK: - LaTeX -> Clean Readable Unicode Math Converter

enum MobileMathFormatter {
    static func format(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip outer math delimiters if present
        if s.hasPrefix("\\[") && s.hasSuffix("\\]") {
            s = String(s.dropFirst(2).dropLast(2))
        } else if s.hasPrefix("$$") && s.hasSuffix("$$") && s.count >= 4 {
            s = String(s.dropFirst(2).dropLast(2))
        } else if s.hasPrefix("\\(") && s.hasSuffix("\\)") {
            s = String(s.dropFirst(2).dropLast(2))
        } else if s.hasPrefix("$") && s.hasSuffix("$") && s.count >= 2 {
            s = String(s.dropFirst().dropLast())
        }

        // Convert LaTeX environments: cases, aligned, align, gather, pmatrix, bmatrix, vmatrix
        s = formatEnvironments(s)

        // Convert \boxed{...} / \fbox{...} inside math into prominent framed notation
        s = replaceOneArgCommand(s, commands: ["\\boxed", "\\fbox"]) { inner in
            let clean = format(inner)
            return "⟦ \(clean) ⟧"
        }

        // Convert \binom{n}{k} / \choose
        s = replaceTwoArgCommand(s, commands: ["\\binom", "\\dbinom", "\\tbinom"]) { n, k in
            "C(\(format(n)), \(format(k)))"
        }

        // Convert \frac{a}{b}, \dfrac{a}{b}, \tfrac{a}{b}, \cfrac{a}{b}
        s = replaceTwoArgCommand(s, commands: ["\\dfrac", "\\tfrac", "\\cfrac", "\\frac"]) { num, den in
            let n = format(num)
            let d = format(den)
            let nWrap = needsParens(n) ? "(\(n))" : n
            let dWrap = needsParens(d) ? "(\(d))" : d
            return "\(nWrap) / \(dWrap)"
        }

        // Convert nth-root \sqrt[n]{x} before standard \sqrt{x}
        s = replaceNthRoot(s)

        // Convert \sqrt{x}
        s = replaceOneArgCommand(s, commands: ["\\sqrt"]) { inner in
            let clean = format(inner)
            return clean.count <= 2 ? "√\(clean)" : "√(\(clean))"
        }

        // Convert \mathbb{R}, \mathbb{N}, \mathbb{Z}, \mathbb{Q}, \mathbb{C}
        s = replaceOneArgCommand(s, commands: ["\\mathbb"]) { inner in
            switch inner.trimmingCharacters(in: .whitespaces) {
            case "R": return "ℝ"
            case "N": return "ℕ"
            case "Z": return "ℤ"
            case "Q": return "ℚ"
            case "C": return "ℂ"
            default: return inner
            }
        }

        // Convert \text{...}, \mathrm{...}, \mathbf{...}, \mathit{...}, \mathcal{...}, \operatorname{...}, \underline{...}
        s = replaceOneArgCommand(s, commands: [
            "\\textbf", "\\textit", "\\text", "\\mathrm", "\\mathbf", "\\mathit",
            "\\mathcal", "\\mathsf", "\\mathtt", "\\operatorname", "\\underline", "\\cancel"
        ]) { inner in
            inner
        }

        // Convert \bar{x}, \overline{x}, \vec{x}, \hat{x}, \tilde{x}
        s = replaceOneArgCommand(s, commands: ["\\bar", "\\overline"]) { inner in
            inner.count == 1 ? "\(inner)\u{0304}" : "(\(format(inner)))̄"
        }
        s = replaceOneArgCommand(s, commands: ["\\vec", "\\overrightarrow"]) { inner in
            inner.count == 1 ? "\(inner)\u{20D7}" : "vec(\(format(inner)))"
        }
        s = replaceOneArgCommand(s, commands: ["\\hat", "\\widehat"]) { inner in
            inner.count == 1 ? "\(inner)\u{0302}" : "\(format(inner))^"
        }
        s = replaceOneArgCommand(s, commands: ["\\tilde", "\\widetilde"]) { inner in
            inner.count == 1 ? "\(inner)\u{0303}" : "~\(format(inner))"
        }

        // Strip sizing / formatting directives
        let stripTokens = [
            "\\bigl", "\\bigr", "\\Bigl", "\\Bigr", "\\biggl", "\\biggr", "\\Biggl", "\\Biggr",
            "\\left", "\\right", "\\displaystyle", "\\textstyle", "\\limits", "\\nolimits",
            "\\phantom", "\\quad", "\\qquad"
        ]
        for tok in stripTokens {
            if tok == "\\quad" || tok == "\\qquad" {
                s = s.replacingOccurrences(of: tok, with: "  ")
            } else {
                s = s.replacingOccurrences(of: tok, with: "")
            }
        }

        // Standard math functions (strip leading backslash)
        let funcNames = [
            "arcsin", "arccos", "arctan", "arccot", "sinh", "cosh", "tanh",
            "sin", "cos", "tan", "cot", "sec", "csc", "tg", "ctg",
            "log", "ln", "lg", "exp", "lim", "max", "min", "sup", "inf", "det", "gcd", "mod", "deg", "arg"
        ]
        for fn in funcNames {
            s = s.replacingOccurrences(of: "\\\(fn)", with: fn)
        }

        // Symbol replacements (longer keys first to avoid partial matches)
        let symbols: [(String, String)] = [
            ("\\Longleftrightarrow", "⇔"),
            ("\\Longrightarrow", "⇒"),
            ("\\Longleftarrow", "⇐"),
            ("\\leftrightarrow", "↔"),
            ("\\Leftrightarrow", "⇔"),
            ("\\longrightarrow", "→"),
            ("\\longleftarrow", "←"),
            ("\\rightarrow", "→"),
            ("\\Rightarrow", "⇒"),
            ("\\leftarrow", "←"),
            ("\\Leftarrow", "⇐"),
            ("\\varepsilon", "ε"),
            ("\\vartheta", "θ"),
            ("\\varphi", "φ"),
            ("\\varrho", "ρ"),
            ("\\therefore", "∴"),
            ("\\because", "∵"),
            ("\\subseteq", "⊆"),
            ("\\supseteq", "⊇"),
            ("\\emptyset", "∅"),
            ("\\varnothing", "∅"),
            ("\\parallel", "∥"),
            ("\\triangle", "△"),
            ("\\implies", "⇒"),
            ("\\partial", "∂"),
            ("\\approx", "≈"),
            ("\\propto", "∝"),
            ("\\forall", "∀"),
            ("\\exists", "∃"),
            ("\\subset", "⊂"),
            ("\\supset", "⊃"),
            ("\\lambda", "λ"),
            ("\\Lambda", "Λ"),
            ("\\degree", "°"),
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
            ("\\ldots", "…"),
            ("\\cdots", "⋯"),
            ("\\vdots", "⋮"),
            ("\\ddots", "⋱"),
            ("\\angle", "∠"),
            ("\\prime", "′"),
            ("\\cdot", "·"),
            ("\\beta", "β"),
            ("\\zeta", "ζ"),
            ("\\iota", "ι"),
            ("\\prod", "∏"),
            ("\\oint", "∮"),
            ("\\sqrt", "√"),
            ("\\perp", "⊥"),
            ("\\circ", "°"),
            ("\\cong", "≅"),
            ("\\dots", "…"),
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
            ("\\sim", "~"),
            ("\\iff", "⇔"),
            ("\\neg", "¬"),
            ("\\land", "∧"),
            ("\\lor", "∨"),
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
            ("\\%", "%"),
            ("\\&", "&"),
            ("\\$", "$"),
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

        // Clean alignment tabs `&`
        s = s.replacingOccurrences(of: " & ", with: " ")
            .replacingOccurrences(of: "&", with: " ")

        // Collapse excessive spaces (preserve newlines)
        while s.contains("   ") {
            s = s.replacingOccurrences(of: "   ", with: "  ")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Detects if a whole block/line is a `\boxed{...}` final answer and extracts its formatted inner content.
    static func extractStandaloneBoxed(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("\\[") && s.hasSuffix("\\]") {
            s = String(s.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if s.hasPrefix("$$") && s.hasSuffix("$$") && s.count >= 4 {
            s = String(s.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if s.hasPrefix("\\(") && s.hasSuffix("\\)") {
            s = String(s.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if s.hasPrefix("$") && s.hasSuffix("$") && s.count >= 2 {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard s.hasPrefix("\\boxed") || s.hasPrefix("\\fbox") else { return nil }
        let prefixLen = s.hasPrefix("\\boxed") ? 6 : 5
        var cursor = s.index(s.startIndex, offsetBy: prefixLen)
        while cursor < s.endIndex && s[cursor] == " " {
            cursor = s.index(after: cursor)
        }
        guard cursor < s.endIndex, s[cursor] == "{",
              let close = findMatchingBrace(in: s, openBrace: cursor) else {
            return nil
        }
        let trailing = String(s[s.index(after: close)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard trailing.isEmpty || trailing == "." else { return nil }
        let inner = String(s[s.index(after: cursor)..<close])
        return format(inner)
    }

    static func formatInlineMathInText(_ text: String) -> String {
        var result = text

        // 0. Replace inline $$ ... $$ on a single line
        result = replaceDelimited(result, open: "$$", close: "$$") { inner in
            format(inner)
        }

        // 1. Replace \( ... \) and \[ ... \] inline
        result = replaceDelimited(result, open: "\\(", close: "\\)") { inner in
            format(inner)
        }
        result = replaceDelimited(result, open: "\\[", close: "\\]") { inner in
            format(inner)
        }

        // 2. Replace $ ... $ (single-line inline math, avoiding currency like $10)
        result = replaceInlineDollars(result)

        // 3. Replace raw \boxed{...} / \fbox{...} even when the model forgot $...$ delimiters!
        if result.contains("\\boxed") || result.contains("\\fbox") {
            result = replaceOneArgCommand(result, commands: ["\\boxed", "\\fbox"]) { inner in
                "**⟦ \(format(inner)) ⟧**"
            }
        }

        // 4. Replace parenthesized raw LaTeX like (m = \rho V) or (n_m = \dfrac{N_A}{M})
        if result.contains("\\") {
            result = replaceParenthesizedLatex(result)
        }

        return result
    }

    private static func formatEnvironments(_ input: String) -> String {
        var s = input
        let envs = ["cases", "aligned", "align*", "align", "gather*", "gather", "pmatrix", "bmatrix", "vmatrix", "matrix", "array"]
        for env in envs {
            let beginTag = "\\begin{\(env)}"
            let endTag = "\\end{\(env)}"
            var search = s.startIndex
            while let bRange = s.range(of: beginTag, range: search..<s.endIndex),
                  let eRange = s.range(of: endTag, range: bRange.upperBound..<s.endIndex) {
                let inner = String(s[bRange.upperBound..<eRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let rows = inner.components(separatedBy: "\\\\")
                    .map { $0.replacingOccurrences(of: "&", with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let rep: String
                if env == "cases" {
                    rep = rows.map { "⎧ \($0)" }.joined(separator: "\n")
                } else if env == "pmatrix" {
                    rep = "( " + rows.joined(separator: " ; ") + " )"
                } else if env == "bmatrix" {
                    rep = "[ " + rows.joined(separator: " ; ") + " ]"
                } else if env == "vmatrix" {
                    rep = "| " + rows.joined(separator: " ; ") + " |"
                } else {
                    rep = rows.joined(separator: "\n")
                }
                s.replaceSubrange(bRange.lowerBound..<eRange.upperBound, with: rep)
                search = s.index(bRange.lowerBound, offsetBy: rep.count, limitedBy: s.endIndex) ?? s.endIndex
            }
        }
        return s
    }

    private static func replaceNthRoot(_ input: String) -> String {
        var out = input
        var search = out.startIndex
        while let range = out.range(of: "\\sqrt[", range: search..<out.endIndex) {
            guard let closeBracket = out[range.upperBound...].firstIndex(of: "]") else {
                search = range.upperBound
                continue
            }
            let degree = String(out[range.upperBound..<closeBracket])
            var cursor = out.index(after: closeBracket)
            while cursor < out.endIndex && out[cursor] == " " {
                cursor = out.index(after: cursor)
            }
            guard cursor < out.endIndex, out[cursor] == "{",
                  let closeBrace = findMatchingBrace(in: out, openBrace: cursor) else {
                search = range.upperBound
                continue
            }
            let radicand = format(String(out[out.index(after: cursor)..<closeBrace]))
            let supDeg = convertMapped(degree, map: superMap) ?? degree
            let rep = "\(supDeg)√(\(radicand))"
            out.replaceSubrange(range.lowerBound..<out.index(after: closeBrace), with: rep)
            search = out.index(range.lowerBound, offsetBy: rep.count, limitedBy: out.endIndex) ?? out.endIndex
        }
        return out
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
                    let looksMath = inner.contains("\\") || inner.contains("_") || inner.contains("^")
                        || inner.contains("=") || inner.contains("+") || inner.contains("-")
                        || inner.contains("*") || inner.contains("/") || inner.contains("<") || inner.contains(">")
                    let looksLikeCurrencyOnly = inner.allSatisfy { $0.isNumber || $0 == "." || $0 == "," }
                    if !inner.isEmpty && !inner.contains("\n") && looksMath && !looksLikeCurrencyOnly {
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

// MARK: - Rich Block Markdown + Math + Boxed Answer + Table Parser

enum MobileRichBlock: Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case divider(id: Int)
    case bullet(id: Int, marker: String, text: String)
    case code(id: Int, language: String, code: String)
    case math(id: Int, formula: String)
    case boxed(id: Int, answer: String)
    case table(id: Int, headers: [String], rows: [[String]])

    var id: Int {
        switch self {
        case .heading(let id, _, _): return id
        case .paragraph(let id, _): return id
        case .divider(let id): return id
        case .bullet(let id, _, _): return id
        case .code(let id, _, _): return id
        case .math(let id, _): return id
        case .boxed(let id, _): return id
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
                    if let boxedAns = MobileMathFormatter.extractStandaloneBoxed(combined) {
                        blocks.append(.boxed(id: nextId, answer: boxedAns))
                    } else {
                        blocks.append(.math(id: nextId, formula: combined))
                    }
                    nextId += 1
                    i = j
                    continue
                }
            }

            // Single-line standalone \boxed{...} (with or without $$ / \[...\] / $...$)
            if let boxedAns = MobileMathFormatter.extractStandaloneBoxed(trimmed) {
                flushParagraph()
                blocks.append(.boxed(id: nextId, answer: boxedAns))
                nextId += 1
                i += 1
                continue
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

                case .boxed(_, let answer):
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption2)
                                .foregroundColor(.green)
                            Text("Ответ")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.green)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(answer)
                                .font(.system(size: fontSizeKey == "lg" ? 20 : 18, weight: .bold, design: .serif))
                                .foregroundColor(.white)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [
                                Color.green.opacity(0.14),
                                Color(red: 0.22, green: 0.44, blue: 0.98).opacity(0.12)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.green.opacity(0.55), lineWidth: 1.5)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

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
    @State private var showHTMLPreview = false

    private var supportsInteractivePreview: Bool {
        let lang = language.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if lang == "html" || lang == "htm" || lang == "svg" { return true }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.hasPrefix("<!doctype html") || trimmed.hasPrefix("<html") || trimmed.hasPrefix("<svg")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(language.isEmpty ? "code" : language)
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                if supportsInteractivePreview {
                    Button {
                        showHTMLPreview = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "eye.fill")
                            Text("Превью")
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(Color(red: 0.45, green: 0.72, blue: 1.0))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(red: 0.22, green: 0.44, blue: 0.98).opacity(0.20))
                        .clipShape(Capsule())
                    }
                }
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
        .sheet(isPresented: $showHTMLPreview) {
            MobileHTMLPreviewSheet(title: language.uppercased().isEmpty ? "HTML Preview" : language.uppercased(), rawCode: code)
        }
    }
}

private struct MobileHTMLWebView: UIViewRepresentable {
    let html: String

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1.0)
        web.scrollView.backgroundColor = web.backgroundColor
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        uiView.loadHTMLString(html, baseURL: nil)
    }
}

private struct MobileHTMLPreviewSheet: View {
    let title: String
    let rawCode: String
    @Environment(\.dismiss) private var dismiss

    private var wrappedHTML: String {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let low = trimmed.lowercased()
        if low.hasPrefix("<!doctype") || low.hasPrefix("<html") {
            return trimmed
        }
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=4.0" />
        <style>
          body { margin: 0; padding: 16px; background: #0d0e12; color: #f5f7fa; font-family: -apple-system, BlinkMacSystemFont, sans-serif; display: flex; justify-content: center; align-items: flex-start; min-height: 100vh; box-sizing: border-box; }
          svg { max-width: 100%; height: auto; }
        </style>
        </head>
        <body>\(trimmed)</body>
        </html>
        """
    }

    var body: some View {
        NavigationStack {
            MobileHTMLWebView(html: wrappedHTML)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Превью · \(title)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}
