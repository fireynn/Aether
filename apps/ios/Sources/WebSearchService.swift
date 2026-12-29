import Foundation

struct WebSearchHit {
    let title: String
    let url: String
    let snippet: String
}

/// Real on-device live web search service so ANY AI model (sub2api, CloudCompute, OpenRouter, Groq, etc.)
/// can answer with fresh web facts and clickable sources even if the model has no native browsing.
enum WebSearchService {
    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 12
        cfg.waitsForConnectivity = true
        return URLSession(configuration: cfg)
    }()

    static func search(query: String, maxResults: Int = 5) async -> [WebSearchHit] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }

        // 1. Try DuckDuckGo HTML lightweight search
        let ddg = await searchDuckDuckGo(query: clean, limit: maxResults)
        if !ddg.isEmpty {
            return ddg
        }

        // 2. Fallback to Wikipedia OpenSearch / Query API (Russian + English)
        let hasCyrillic = clean.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil
        let wiki = await searchWikipedia(query: clean, lang: hasCyrillic ? "ru" : "en", limit: maxResults)
        return wiki
    }

    static func formatContextBlock(query: String, hits: [WebSearchHit]) -> String {
        guard !hits.isEmpty else { return "" }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        var lines: [String] = [
            "[РЕЗУЛЬТАТЫ ПОИСКА В ИНТЕРНЕТЕ (\(df.string(from: Date()))) по запросу: «\(query)»]"
        ]
        for (i, hit) in hits.enumerated() {
            lines.append("\(i + 1). \(hit.title)\n   URL: \(hit.url)\n   \(hit.snippet)")
        }
        lines.append("[Используй эти актуальные данные в ответе и указывай ссылки на источники.]")
        return lines.joined(separator: "\n")
    }

    private static func searchDuckDuckGo(query: String, limit: Int) async -> [WebSearchHit] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://html.duckduckgo.com/html/?q=\(encoded)") else {
            return []
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", forHTTPHeaderField: "User-Agent")

        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let html = String(data: data, encoding: .utf8) else {
            return []
        }

        var results: [WebSearchHit] = []
        let titleRx = try? NSRegularExpression(pattern: #"<a[^>]*class="result__a"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>"#, options: [.caseInsensitive])
        let snippetRx = try? NSRegularExpression(pattern: #"class="result__snippet"[^>]*>([\s\S]*?)</(?:a|div|span)>"#, options: [.caseInsensitive])

        let ns = html as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        let titleMatches = titleRx?.matches(in: html, range: fullRange) ?? []
        let snippetMatches = snippetRx?.matches(in: html, range: fullRange) ?? []

        for (idx, m) in titleMatches.prefix(limit).enumerated() {
            guard m.numberOfRanges >= 3 else { continue }
            var href = htmlUnescape(ns.substring(with: m.range(at: 1)))
            if let range = href.range(of: "uddg=") {
                let rawTarget = String(href[range.upperBound...]).components(separatedBy: "&").first ?? ""
                if let decoded = rawTarget.removingPercentEncoding, !decoded.isEmpty {
                    href = decoded
                }
            }
            let title = stripHTML(ns.substring(with: m.range(at: 2)))
            var snippet = ""
            if idx < snippetMatches.count, snippetMatches[idx].numberOfRanges >= 2 {
                snippet = stripHTML(ns.substring(with: snippetMatches[idx].range(at: 1)))
            }
            if !title.isEmpty && !href.isEmpty {
                results.append(WebSearchHit(title: title, url: href, snippet: snippet))
            }
        }
        return results
    }

    private static func searchWikipedia(query: String, lang: String, limit: Int) async -> [WebSearchHit] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://\(lang).wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encoded)&srlimit=\(limit)&format=json") else {
            return []
        }
        guard let (data, resp) = try? await session.data(from: url),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let queryObj = root["query"] as? [String: Any],
              let items = queryObj["search"] as? [[String: Any]] else {
            return []
        }
        return items.compactMap { item in
            guard let title = item["title"] as? String else { return nil }
            let snippet = stripHTML((item["snippet"] as? String) ?? "")
            let slug = title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title
            return WebSearchHit(title: title, url: "https://\(lang).wikipedia.org/wiki/\(slug)", snippet: snippet)
        }
    }

    private static func stripHTML(_ raw: String) -> String {
        var s = raw
        if let rx = try? NSRegularExpression(pattern: "<[^>]+>", options: []) {
            s = rx.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: " ")
        }
        return htmlUnescape(s)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func htmlUnescape(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }
}
