import Foundation

/// Normalized reasoning / thinking effort tier extracted from model IDs/names or API parameters.
enum ModelEffortLevel: Int, CaseIterable, Comparable, Identifiable {
    case off = 0
    case minimal = 1
    case low = 2
    case medium = 3
    case think = 4
    case high = 5
    case xhigh = 6

    var id: Int { rawValue }

    static func < (lhs: ModelEffortLevel, rhs: ModelEffortLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var shortLabel: String {
        switch self {
        case .off: return "Выкл"
        case .minimal: return "Min"
        case .low: return "Low"
        case .medium: return "Med"
        case .think: return "Think"
        case .high: return "High"
        case .xhigh: return "Extra"
        }
    }

    var apiEffortValue: String {
        switch self {
        case .off: return "auto"
        case .minimal: return "low"
        case .low: return "low"
        case .medium: return "medium"
        case .think: return "high"
        case .high: return "high"
        case .xhigh: return "xhigh"
        }
    }

    var badgeLabel: String? {
        self == .off ? nil : shortLabel
    }
}

struct ModelVariantOption: Identifiable {
    let effort: ModelEffortLevel
    let model: AetherModelInfo

    var id: String { "\(effort.rawValue)::\(model.id)" }
}

/// Unified model card (either merged from multiple suffix-variant IDs like `gemini-4-neon-low/extra`
/// or a single model that uses API-level `reasoning_effort` when reasoning-capable).
struct SmartModelCard: Identifiable {
    let provider: AetherProvider
    let brand: String
    let series: String
    let displayName: String
    let baseKey: String
    let variants: [ModelVariantOption]
    let defaultModel: AetherModelInfo
    let isVariantMerged: Bool
    let supportsVision: Bool
    let isReasoningCapable: Bool
    let inputRateUsd: Double
    let outputRateUsd: Double

    var id: String { "\(provider.rawValue)::\(baseKey)" }
    var isFree: Bool { inputRateUsd == 0 && outputRateUsd == 0 }
    var blendedRate: Double { inputRateUsd + outputRateUsd }

    func contains(modelId: String) -> Bool {
        if defaultModel.id == modelId { return true }
        return variants.contains(where: { $0.model.id == modelId })
    }

    func activeVariant(for modelId: String) -> ModelVariantOption? {
        variants.first(where: { $0.model.id == modelId })
    }
}

struct SmartSeriesGroup: Identifiable {
    let brand: String
    let series: String
    let cards: [SmartModelCard]

    var id: String { "\(brand)::\(series)" }
    var modelCount: Int { cards.count }
    var hasFree: Bool { cards.contains(where: \.isFree) }
}

struct SmartBrandGroup: Identifiable {
    let brand: String
    let seriesGroups: [SmartSeriesGroup]

    var id: String { brand }
    var totalCards: Int { seriesGroups.reduce(0) { $0 + $1.cards.count } }
    var hasFree: Bool { seriesGroups.contains(where: \.hasFree) }
    var minInputUsd: Double {
        seriesGroups.flatMap(\.cards).map(\.inputRateUsd).min() ?? 0
    }
}

enum ModelCatalogParser {
    private struct ParsedCandidate {
        let provider: AetherProvider
        let model: AetherModelInfo
        let brand: String
        let baseRawId: String
        let baseKey: String
        let freeSuffix: Bool
        let detectedEffort: ModelEffortLevel?
        let cleanDisplayName: String
        let series: String
    }

    private static let nonEffortMediumPrefixes: [String] = [
        "mistral", "pixtral", "ministral", "magistral", "codestral", "devstral", "command", "nova"
    ]

    private static let nonEffortMaxPrefixes: [String] = [
        "qwen", "command", "abab", "ernie", "hunyuan", "doubao", "glm"
    ]

    private static let gluedLowWordBlacklist: [String] = [
        "flow", "glow", "slow", "below", "allow", "shadow", "yellow", "follow",
        "window", "know", "show", "grow", "blow", "crow", "snow", "throw", "row"
    ]

    private static let gluedHighWordBlacklist: [String] = [
        "thigh", "sigh", "nigh"
    ]

    // MARK: - Effort Extraction from ID & Display Name

    static func stripEffortFromIdentifier(_ raw: String) -> (stem: String, effort: ModelEffortLevel?) {
        var work = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !work.isEmpty else { return (work, nil) }

        // Preserve `:free` outside effort parsing (strip temporarily and handle via caller)
        let lower = work.lowercased()

        // 1. Check OpenRouter-style `:thinking` tag
        if lower.hasSuffix(":thinking") {
            let stem = String(work.dropLast(":thinking".count))
            return (stem, .think)
        }

        // 2. Check parenthesized effort in display names like "Gemini 4 Neon (Extra)" or "(Low)"
        let parenPatterns: [(String, ModelEffortLevel)] = [
            ("(no thinking)", .off),
            ("(nothinking)", .off),
            ("(none)", .off),
            ("(off)", .off),
            ("(minimal)", .minimal),
            ("(min)", .minimal),
            ("(low)", .low),
            ("(medium)", .medium),
            ("(med)", .medium),
            ("(thinking)", .think),
            ("(think)", .think),
            ("(high)", .high),
            ("(extra)", .xhigh),
            ("(xhigh)", .xhigh),
            ("(x-high)", .xhigh),
            ("(max)", .xhigh)
        ]
        for (pat, eff) in parenPatterns {
            if lower.hasSuffix(pat) {
                let stem = String(work.dropLast(pat.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if stem.count >= 3 {
                    return (stem, eff)
                }
            }
        }

        // 3. Check delimited suffixes (`-`, `_`, `/`, ` `) — longest/most specific first!
        let delimitedTokens: [(String, ModelEffortLevel)] = [
            ("thinking-xhigh", .xhigh), ("thinking_xhigh", .xhigh), ("thinking xhigh", .xhigh),
            ("thinking-extra", .xhigh), ("thinking_extra", .xhigh), ("thinking extra", .xhigh),
            ("thinking-max", .xhigh),   ("thinking_max", .xhigh),   ("thinking max", .xhigh),
            ("thinking-high", .high),   ("thinking_high", .high),   ("thinking high", .high),
            ("thinking-medium", .medium), ("thinking_medium", .medium), ("thinking medium", .medium),
            ("thinking-med", .medium),  ("thinking_med", .medium),  ("thinking med", .medium),
            ("thinking-low", .low),     ("thinking_low", .low),     ("thinking low", .low),
            ("thinking-minimal", .minimal), ("thinking_minimal", .minimal),
            ("thinking-none", .off),    ("thinking_none", .off),
            ("thinking-off", .off),     ("thinking_off", .off),
            ("no-thinking", .off),      ("no_thinking", .off),      ("no thinking", .off),
            ("nothinking", .off),
            ("x-high", .xhigh),         ("x_high", .xhigh),         ("x high", .xhigh),
            ("xhigh", .xhigh),
            ("extra", .xhigh),
            ("minimal", .minimal),
            ("medium", .medium),
            ("thinking", .think),
            ("think", .think),
            ("high", .high),
            ("low", .low),
            ("med", .medium),
            ("min", .minimal),
            ("none", .off),
            ("off", .off),
            ("max", .xhigh)
        ]

        let delimiters: [Character] = ["-", "_", " ", ":"]
        for (tok, eff) in delimitedTokens {
            for d in delimiters {
                let suffix = "\(d)\(tok)"
                if lower.hasSuffix(suffix) {
                    let stem = String(work.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                    let stemLow = stem.lowercased()
                    guard stem.count >= 3 else { continue }
                    // Guard against model-size words like "mistral-medium" or "qwen-max"
                    if eff == .medium && nonEffortMediumPrefixes.contains(where: { stemLow == $0 || stemLow.hasSuffix("/\($0)") || stemLow.hasPrefix("\($0)-") && !stemLow.contains("think") && stemLow.split(separator: "-").count <= 2 }) {
                        // Specifically guard mistral-medium, pixtral-medium, etc.
                        if stemLow.hasSuffix("mistral") || stemLow.hasSuffix("pixtral") || stemLow.hasSuffix("ministral") || stemLow.hasSuffix("magistral") || stemLow.hasSuffix("codestral") || stemLow.hasSuffix("devstral") || stemLow.hasSuffix("command") || stemLow.hasSuffix("nova") {
                            continue
                        }
                    }
                    if tok == "max" && nonEffortMaxPrefixes.contains(where: { stemLow.contains($0) }) {
                        continue
                    }
                    if tok == "min" && stemLow.hasSuffix("ge") { // never split "gemin"
                        continue
                    }
                    work = stem
                    return (work, eff)
                }
            }
        }

        // 4. Check glued (no-hyphen) suffixes like "gemini-4-neonmedium", "gemini-4-neonextra", "gemini-4-neonlow"
        let gluedTokens: [(String, ModelEffortLevel)] = [
            ("nothinking", .off),
            ("thinking", .think),
            ("minimal", .minimal),
            ("medium", .medium),
            ("xhigh", .xhigh),
            ("extra", .xhigh),
            ("high", .high),
            ("low", .low)
        ]

        for (tok, eff) in gluedTokens {
            if lower.hasSuffix(tok) && lower.count > tok.count + 4 {
                if tok == "low" && gluedLowWordBlacklist.contains(where: { lower.hasSuffix($0) }) {
                    continue
                }
                if tok == "high" && gluedHighWordBlacklist.contains(where: { lower.hasSuffix($0) }) {
                    continue
                }
                let stem = String(work.dropLast(tok.count))
                guard let lastChar = stem.last, lastChar.isLetter || lastChar.isNumber else { continue }
                let stemLow = stem.lowercased()
                if eff == .medium && (stemLow.hasSuffix("mistral") || stemLow.hasSuffix("pixtral") || stemLow.hasSuffix("magistral")) {
                    continue
                }
                return (stem, eff)
            }
        }

        return (work, nil)
    }

    // MARK: - Normalization, Series & Brand Cleaning

    static func cleanDisplayName(from id: String, originalName: String, brand: String, effortStrippedStem: String) -> String {
        // Choose the richer human-readable source: if originalName is human-friendly (different from raw id), clean it too!
        let useOriginal = !originalName.isEmpty && originalName != id
        var source = useOriginal ? originalName : effortStrippedStem

        // Strip effort suffix from display name as well if we used originalName
        if useOriginal {
            let (strippedName, _) = stripEffortFromIdentifier(source)
            source = strippedName
        }

        // Strip leading provider / brand prefix like "google/", "anthropic/", "Google:", "Gemini:", "OpenAI:"
        if let slashIdx = source.firstIndex(of: "/") {
            let afterSlash = String(source[source.index(after: slashIdx)...])
            if !afterSlash.isEmpty {
                source = afterSlash
            }
        }

        // Handle "Gemini: 4 Argon" vs "Google: Gemini 2.5 Pro" vs "Anthropic: Claude Sonnet 4.6"
        if let colonRange = source.range(of: ":") {
            let lhs = String(source[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = String(source[colonRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let lhsLow = lhs.lowercased()
            let brandPrefixes: Set<String> = [
                "google", "anthropic", "openai", "deepseek", "xai", "x-ai", "meta", "meta-llama",
                "qwen", "mistral", "mistralai", "nvidia", "cohere", "perplexity", "moonshotai", "z-ai", "zhipu"
            ]
            if brandPrefixes.contains(lhsLow) && !rhs.isEmpty {
                source = rhs
            } else if !lhs.isEmpty && !rhs.isEmpty && lhsLow != "free" && !rhs.lowercased().hasPrefix("free") {
                // e.g. "Gemini: 4 Argon" -> "Gemini 4 Argon"
                source = "\(lhs) \(rhs)"
            }
        }

        // Remove trailing ":free" for display (badge already shows "Бесплатно")
        if source.lowercased().hasSuffix(":free") {
            source = String(source.dropLast(":free".count))
        }

        // Replace `-` and `_` with spaces, keeping decimal versions like "4.5" or "2.5" intact
        let hasSpaces = source.contains(" ")
        if !hasSpaces {
            source = prettifySlug(source)
        } else {
            source = source
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "  ", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return source.isEmpty ? originalName : source
    }

    private static func prettifySlug(_ slug: String) -> String {
        // Normalize version hyphen pairs like "4-5" or "3-7" -> "4.5" / "3.7" in Claude/Gemini names
        var s = slug
        if let regex = try? NSRegularExpression(pattern: "(?i)(claude|sonnet|opus|haiku|fable|gemini|qwen|llama|grok)[-_ ](\\d)[-_](\\d)(?=$|[-_ ])", options: []) {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "$1 $2.$3")
        }

        let tokens = s
            .replacingOccurrences(of: "_", with: "-")
            .split(separator: "-")
            .map(String.init)
            .filter { !$0.isEmpty }

        let specialCasing: [String: String] = [
            "gpt": "GPT",
            "gpt4o": "GPT-4o",
            "4o": "4o",
            "vl": "VL",
            "it": "IT",
            "oss": "OSS",
            "r1": "R1",
            "r2": "R2",
            "v2": "V2",
            "v3": "V3",
            "v4": "V4",
            "ai": "AI",
            "qwq": "QwQ",
            "deepseek": "DeepSeek",
            "chatgpt": "ChatGPT",
            "codestral": "Codestral",
            "pixtral": "Pixtral",
            "magistral": "Magistral",
            "devstral": "Devstral",
            "nemotron": "Nemotron",
            "openai": "OpenAI",
            "xai": "xAI"
        ]

        var out: [String] = []
        var i = 0
        while i < tokens.count {
            let t = tokens[i]
            let low = t.lowercased()
            // Join "gpt" + "5" -> "GPT-5", "gpt" + "4o" -> "GPT-4o", "gpt" + "4.1" -> "GPT-4.1"
            if low == "gpt", i + 1 < tokens.count {
                let next = tokens[i + 1]
                out.append("GPT-\(next)")
                i += 2
                continue
            }
            if let special = specialCasing[low] {
                out.append(special)
            } else if low.hasPrefix("o") && low.count == 2 && low.last?.isNumber == true {
                out.append(low) // o1, o3, o4
            } else if t.first?.isNumber == true {
                out.append(t.uppercased().hasSuffix("B") ? t.uppercased() : t)
            } else {
                out.append(t.prefix(1).uppercased() + t.dropFirst())
            }
            i += 1
        }
        return out.joined(separator: " ")
    }

    static func detectSeries(brand: String, displayName: String, rawId: String) -> String {
        let s = "\(displayName) \(rawId)".lowercased()

        switch brand {
        case "Google":
            if s.contains("nano-banana") || s.contains("nano banana") || s.contains("nanobanana") {
                return "Nano Banana"
            }
            if s.contains("imagen") {
                return "Imagen"
            }
            if s.contains("gemma") {
                if matchesVersion(s, "4") { return "Gemma 4" }
                if matchesVersion(s, "3") { return "Gemma 3" }
                if matchesVersion(s, "2") { return "Gemma 2" }
                return "Gemma"
            }
            if matchesVersion(s, "4") { return "Gemini 4" }
            if matchesVersion(s, "3.5") || matchesVersion(s, "3") { return "Gemini 3" }
            if matchesVersion(s, "2.5") { return "Gemini 2.5" }
            if matchesVersion(s, "2.0") || matchesVersion(s, "2") { return "Gemini 2" }
            if matchesVersion(s, "1.5") { return "Gemini 1.5" }
            return "Gemini"

        case "Anthropic":
            if s.contains("fable") {
                if s.contains("4.6") || s.contains("4-6") { return "Fable 4.6" }
                if s.contains("4.5") || s.contains("4-5") { return "Fable 4.5" }
                if matchesVersion(s, "4") { return "Fable 4" }
                return "Fable"
            }
            if s.contains("4.6") || s.contains("4-6") { return "Claude 4.6" }
            if s.contains("4.5") || s.contains("4-5") { return "Claude 4.5" }
            if s.contains("4.1") || s.contains("4-1") || s.contains("claude 4") || s.contains("claude-4") || s.contains("sonnet-4") || s.contains("opus-4") || s.contains("haiku-4") {
                return "Claude 4"
            }
            if s.contains("3.7") || s.contains("3-7") { return "Claude 3.7" }
            if s.contains("3.5") || s.contains("3-5") { return "Claude 3.5" }
            return "Claude"

        case "OpenAI":
            if s.contains("gpt-5") || s.contains("gpt 5") { return "GPT-5" }
            if s.contains("gpt-4.5") || s.contains("gpt 4.5") { return "GPT-4.5" }
            if s.contains("gpt-4.1") || s.contains("gpt 4.1") { return "GPT-4.1" }
            if s.contains("gpt-4o") || s.contains("gpt 4o") { return "GPT-4o" }
            if s.contains("gpt-4") || s.contains("gpt 4") { return "GPT-4" }
            if s.contains("gpt-oss") || s.contains("gpt oss") { return "GPT-OSS" }
            if s.contains("o4") || s.contains("o3") || s.contains("o1") { return "OpenAI o-series" }
            return "OpenAI"

        case "DeepSeek":
            if s.contains("r2") { return "DeepSeek R2" }
            if s.contains("r1") { return "DeepSeek R1" }
            if s.contains("v4") { return "DeepSeek V4" }
            if s.contains("v3") { return "DeepSeek V3" }
            return "DeepSeek"

        case "xAI":
            if matchesVersion(s, "4") { return "Grok 4" }
            if matchesVersion(s, "3") { return "Grok 3" }
            if matchesVersion(s, "2") { return "Grok 2" }
            return "Grok"

        case "Meta":
            if s.contains("llama 4") || s.contains("llama-4") { return "Llama 4" }
            if s.contains("llama 3") || s.contains("llama-3") { return "Llama 3" }
            return "Llama"

        case "Qwen":
            if s.contains("qwq") { return "QwQ" }
            if s.contains("qwen3") || s.contains("qwen-3") || s.contains("qwen 3") { return "Qwen 3" }
            if s.contains("qwen2.5") || s.contains("qwen-2.5") || s.contains("qwen 2.5") { return "Qwen 2.5" }
            return "Qwen"

        case "Mistral":
            if s.contains("magistral") { return "Magistral" }
            if s.contains("codestral") { return "Codestral" }
            if s.contains("pixtral") { return "Pixtral" }
            if s.contains("devstral") { return "Devstral" }
            return "Mistral"

        case "NVIDIA":
            if s.contains("nemotron 3") || s.contains("nemotron-3") { return "Nemotron 3" }
            return "NVIDIA"

        default:
            return brand
        }
    }

    private static func matchesVersion(_ text: String, _ ver: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: ver)
        let pattern = "(?:^|[\\s:\\-_/])\(escaped)(?:$|[\\s:\\-_/\\.])"
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private static func canonicalMergeKey(from stem: String, isFree: Bool) -> String {
        // Strip leading provider prefix "google/" or "Google:" so "google/gemini-4-neon" and "gemini-4-neon" align within same provider
        var s = stem.lowercased()
        if let slash = s.firstIndex(of: "/") {
            let after = String(s[s.index(after: slash)...])
            if !after.isEmpty { s = after }
        }
        // Normalize version separators "4-5" vs "4.5" and remove punctuation/spaces
        let cleaned = s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
        let base = String(String.UnicodeScalarView(cleaned))
        return isFree ? "\(base)::free" : base
    }

    // MARK: - Build Smart Cards for a Provider

    static func buildCards(
        for provider: AetherProvider,
        models: [AetherModelInfo],
        smartGrouping: Bool
    ) -> [SmartModelCard] {
        guard !models.isEmpty else { return [] }

        if !smartGrouping {
            return models.map { m in
                let brand = AetherModelInfo.detectBrand(id: m.id, provider: provider)
                let rates = AetherModelInfo.effectiveRatesPerMillion(providerRaw: provider.rawValue, modelId: m.id, info: m)
                return SmartModelCard(
                    provider: provider,
                    brand: brand,
                    series: brand,
                    displayName: m.name.isEmpty ? m.id : m.name,
                    baseKey: m.id,
                    variants: [ModelVariantOption(effort: .off, model: m)],
                    defaultModel: m,
                    isVariantMerged: false,
                    supportsVision: m.supportsVision,
                    isReasoningCapable: m.isReasoningCapable,
                    inputRateUsd: rates.input,
                    outputRateUsd: rates.output
                )
            }
        }

        // Pass 1: Extract candidate base key and effort suffix for every model
        var candidates: [ParsedCandidate] = []
        for m in models {
            let brand = AetherModelInfo.detectBrand(id: m.id, provider: provider)
            let isFreeTag = m.id.lowercased().hasSuffix(":free") || m.id.lowercased() == "openrouter/free"
            let idWithoutFree = isFreeTag && m.id.lowercased().hasSuffix(":free")
                ? String(m.id.dropLast(":free".count))
                : m.id

            let (idStem, idEffort) = stripEffortFromIdentifier(idWithoutFree)
            let (_, nameEffort) = stripEffortFromIdentifier(m.name)
            let effort = idEffort ?? nameEffort

            let baseKey = canonicalMergeKey(from: idStem, isFree: isFreeTag)
            let cleanName = cleanDisplayName(from: m.id, originalName: m.name, brand: brand, effortStrippedStem: idStem)
            let series = detectSeries(brand: brand, displayName: cleanName, rawId: idStem)

            candidates.append(ParsedCandidate(
                provider: provider,
                model: m,
                brand: brand,
                baseRawId: idStem,
                baseKey: baseKey.isEmpty ? m.id.lowercased() : baseKey,
                freeSuffix: isFreeTag,
                detectedEffort: effort,
                cleanDisplayName: cleanName,
                series: series
            ))
        }

        // Pass 2: Group by baseKey within this provider
        let grouped = Dictionary(grouping: candidates, by: \.baseKey)
        var cards: [SmartModelCard] = []

        for (baseKey, items) in grouped {
            // Check if this group actually represents distinct effort variants (e.g. low/medium/high/extra or base + thinking)
            var byEffort: [ModelEffortLevel: ParsedCandidate] = [:]
            for item in items {
                let eff = item.detectedEffort ?? .off
                if let existing = byEffort[eff] {
                    // Prefer the cleaner/shorter ID when two IDs map to the exact same effort slot (e.g. base vs -none)
                    if item.model.id.count < existing.model.id.count {
                        byEffort[eff] = item
                    }
                } else {
                    byEffort[eff] = item
                }
            }

            if byEffort.count >= 2 {
                let sortedVariants = byEffort
                    .sorted { $0.key < $1.key }
                    .map { ModelVariantOption(effort: $0.key, model: $0.value.model) }

                // Prefer medium -> low -> off -> first as default representative
                let preferredDefault =
                    byEffort[.medium]?.model ??
                    byEffort[.off]?.model ??
                    byEffort[.low]?.model ??
                    sortedVariants.first!.model

                let rep = byEffort[.off] ?? byEffort[.medium] ?? items.first!
                let rates = AetherModelInfo.effectiveRatesPerMillion(
                    providerRaw: provider.rawValue,
                    modelId: preferredDefault.id,
                    info: preferredDefault
                )
                let anyVision = items.contains(where: { $0.model.supportsVision })

                cards.append(SmartModelCard(
                    provider: provider,
                    brand: rep.brand,
                    series: rep.series,
                    displayName: rep.cleanDisplayName,
                    baseKey: baseKey,
                    variants: sortedVariants,
                    defaultModel: preferredDefault,
                    isVariantMerged: true,
                    supportsVision: anyVision,
                    isReasoningCapable: true,
                    inputRateUsd: rates.input,
                    outputRateUsd: rates.output
                ))
            } else {
                // Singleton or non-effort siblings: emit individually with clean series + display name
                for item in items {
                    let m = item.model
                    let rates = AetherModelInfo.effectiveRatesPerMillion(
                        providerRaw: provider.rawValue,
                        modelId: m.id,
                        info: m
                    )
                    // If a singleton had a fixed effort suffix like "-extra", show it neatly so info isn't hidden
                    let title: String
                    if let eff = item.detectedEffort, let badge = eff.badgeLabel, !item.cleanDisplayName.lowercased().contains(badge.lowercased()) {
                        title = "\(item.cleanDisplayName) (\(badge))"
                    } else {
                        title = item.cleanDisplayName
                    }

                    cards.append(SmartModelCard(
                        provider: provider,
                        brand: item.brand,
                        series: item.series,
                        displayName: title,
                        baseKey: m.id,
                        variants: [ModelVariantOption(effort: item.detectedEffort ?? .off, model: m)],
                        defaultModel: m,
                        isVariantMerged: false,
                        supportsVision: m.supportsVision,
                        isReasoningCapable: m.isReasoningCapable || item.detectedEffort != nil,
                        inputRateUsd: rates.input,
                        outputRateUsd: rates.output
                    ))
                }
            }
        }

        return cards
    }

    /// Finds the active `SmartModelCard` (and active variant, if variant-merged) for the chat top bar & quick effort menu.
    static func resolveActiveCard(
        providerRaw: String,
        modelId: String,
        models: [AetherModelInfo],
        smartGrouping: Bool
    ) -> SmartModelCard? {
        guard let provider = AetherProvider(rawValue: providerRaw.lowercased()), !modelId.isEmpty else {
            return nil
        }
        let cards = buildCards(for: provider, models: models, smartGrouping: smartGrouping)
        return cards.first(where: { $0.contains(modelId: modelId) })
    }
}
