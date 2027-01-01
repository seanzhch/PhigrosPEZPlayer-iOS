import Foundation

struct SimpleHTMLParser {
    struct ParseResult {
        let title: String
        let blocks: [PageBlock]
    }

    static func parse(_ html: String, base: URL) -> ParseResult {
        var clean = html
        clean = replace(clean, pattern: "<!--[\\s\\S]*?-->", with: " ")
        clean = replace(clean, pattern: "<(script|style|noscript|svg|iframe)\\b[^>]*>[\\s\\S]*?</\\1>", with: " ")

        let title = decodeEntities(firstGroup(clean, pattern: "<title[^>]*>([\\s\\S]*?)</title>"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var blocks: [PageBlock] = []

        for m in matches(clean, pattern: "<h([1-3])\\b[^>]*>([\\s\\S]*?)</h\\1>") where m.count >= 3 {
            let text = plainText(m[2])
            if text.count >= 2 {
                blocks.append(PageBlock(kind: .heading, text: String(text.prefix(180))))
            }
        }
        if blocks.count > 6 { blocks = Array(blocks.prefix(6)) }

        for m in matches(clean, pattern: "<(p|li|blockquote)\\b[^>]*>([\\s\\S]*?)</\\1>") where m.count >= 3 {
            let text = plainText(m[2])
            if text.count >= 2 {
                blocks.append(PageBlock(kind: .paragraph, text: String(text.prefix(700))))
            }
            if blocks.count >= 60 { break }
        }

        var seenLinks = Set<String>()
        for m in matches(clean, pattern: "<a\\b[^>]*href=[\"']?([^\"'\\s>]+)[\"']?[^>]*>([\\s\\S]*?)</a>") where m.count >= 3 {
            guard let abs = resolve(m[1], base: base), abs.hasPrefix("http") else { continue }
            if seenLinks.contains(abs) { continue }
            seenLinks.insert(abs)
            let label = plainText(m[2])
            blocks.append(PageBlock(kind: .link, text: label.isEmpty ? abs : String(label.prefix(140)), url: abs))
            if seenLinks.count >= 80 { break }
        }

        var seenImages = Set<String>()
        for m in matches(clean, pattern: "<img\\b[^>]*src=[\"']?([^\"'\\s>]+)[\"']?") where m.count >= 2 {
            guard let abs = resolve(m[1], base: base), abs.hasPrefix("http") else { continue }
            if seenImages.contains(abs) { continue }
            seenImages.insert(abs)
            blocks.append(PageBlock(kind: .image, text: "", url: abs))
            if seenImages.count >= 10 { break }
        }

        var seenVideos = Set<String>()
        for m in matches(clean, pattern: "<(?:video|source)\\b[^>]*src=[\"']?([^\"'\\s>]+)[\"']?") where m.count >= 2 {
            guard let abs = resolve(m[1], base: base), abs.hasPrefix("http") else { continue }
            if seenVideos.contains(abs) { continue }
            seenVideos.insert(abs)
            blocks.append(PageBlock(kind: .video, text: abs, url: abs))
            if seenVideos.count >= 8 { break }
        }

        if blocks.isEmpty {
            let text = plainText(clean)
            if !text.isEmpty {
                blocks.append(PageBlock(kind: .paragraph, text: String(text.prefix(2500))))
            }
        }
        return ParseResult(title: title, blocks: blocks)
    }

    private static func matches(_ text: String, pattern: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return []
        }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        return regex.matches(in: text, options: [], range: range).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    private static func firstGroup(_ text: String, pattern: String) -> String {
        matches(text, pattern: pattern).first?.dropFirst().first ?? ""
    }

    private static func replace(_ text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return text
        }
        let ns = text as NSString
        return regex.stringByReplacingMatches(in: text, options: [],
                                              range: NSRange(location: 0, length: ns.length),
                                              withTemplate: replacement)
    }

    private static func plainText(_ raw: String) -> String {
        var s = replace(raw, pattern: "<br\\s*/?>|</p>|</div>|</li>", with: "\n")
        s = replace(s, pattern: "<[^>]+>", with: " ")
        s = decodeEntities(s)
        let lines = s.split(separator: "\n").map { line in
            line.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        }.filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeEntities(_ s: String) -> String {
        var out = s
        let map: [String: String] = [
            "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"",
            "&#39;": "'", "&apos;": "'", "&nbsp;": " ", "&mdash;": "—",
            "&ndash;": "–", "&hellip;": "…", "&copy;": "©"
        ]
        for (k, v) in map { out = out.replacingOccurrences(of: k, with: v) }
        return out
    }

    private static func resolve(_ raw: String, base: URL) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let u = URL(string: trimmed, relativeTo: base) {
            return u.absoluteString
        }
        return nil
    }
}
