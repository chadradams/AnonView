import Foundation

private let htmlEntityReplacements: [String: String] = [
    "&amp;": "&",
    "&lt;": "<",
    "&gt;": ">",
    "&quot;": "\"",
    "&#039;": "'",
    "&#39;": "'",
    "&apos;": "'",
    "&nbsp;": " ",
]

private let markdownSpecialCharacters = ["\\", "[", "]", "(", ")", "*", "_", "`", "~", "#", "+", "-", "!", "|", "{", "}", "."]

extension String {
    var lightlyParsedHTML: String {
        let replacedBreaks = self
            .replacingOccurrences(of: "<br>", with: "\n")
            .replacingOccurrences(of: "<br/>", with: "\n")
            .replacingOccurrences(of: "<br />", with: "\n")

        let strippedTags = replacedBreaks.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )

        return decodeHTMLEntities(in: strippedTags)
    }

    var commentMarkdown: String {
        let replacedBreaks = self
            .replacingOccurrences(of: "<br>", with: "\n")
            .replacingOccurrences(of: "<br/>", with: "\n")
            .replacingOccurrences(of: "<br />", with: "\n")

        let anchorPattern = #"<a\b[^>]*href="([^"]+)"[^>]*>(.*?)</a>"#
        guard let regex = try? NSRegularExpression(pattern: anchorPattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return replacedBreaks.lightlyParsedHTML
        }

        let nsString = replacedBreaks as NSString
        let matches = regex.matches(in: replacedBreaks, range: NSRange(location: 0, length: nsString.length))
        var transformed = replacedBreaks

        for match in matches.reversed() where match.numberOfRanges == 3 {
            let href = decodeHTMLEntities(in: nsString.substring(with: match.range(at: 1)))
            let linkText = nsString.substring(with: match.range(at: 2)).lightlyParsedHTML
            let destination = normalizedLinkDestination(for: href)
            let escapedText = escapeMarkdownText(linkText)
            let markdownLink = "[\(escapedText)](\(destination))"

            if let range = Range(match.range, in: transformed) {
                transformed.replaceSubrange(range, with: markdownLink)
            }
        }

        let strippedTags = transformed.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )
        return decodeHTMLEntities(in: strippedTags)
    }
}

private func normalizedLinkDestination(for href: String) -> String {
    let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)

    if trimmed.hasPrefix("#p") {
        let postID = trimmed.dropFirst(2)
        return "anonview://post/\(postID)"
    }

    if trimmed.hasPrefix("//") {
        return "https:\(trimmed)"
    }

    if trimmed.hasPrefix("/") {
        return "https://boards.4chan.org\(trimmed)"
    }

    return trimmed
}

private func decodeHTMLEntities(in source: String) -> String {
    let pattern = #"&(?:[A-Za-z]+|#[0-9]+|#[xX][0-9a-fA-F]+);"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return source }

    let original = source as NSString
    let matches = regex.matches(in: source, range: NSRange(location: 0, length: original.length))
    var decoded = source

    for match in matches.reversed() {
        let entity = original.substring(with: match.range)
        var replacement = htmlEntityReplacements[entity]
        if replacement == nil, entity.hasPrefix("&#") {
            let digits = entity.dropFirst(2).dropLast()
            let isHex = digits.first == "x" || digits.first == "X"
            let number = isHex ? digits.dropFirst() : digits[...]
            if let codePoint = UInt32(number, radix: isHex ? 16 : 10),
               let scalar = UnicodeScalar(codePoint) {
                replacement = String(scalar)
            }
        }
        if let replacement, let range = Range(match.range, in: decoded) {
            decoded.replaceSubrange(range, with: replacement)
        }
    }

    return decoded
}

private func escapeMarkdownText(_ source: String) -> String {
    var escaped = source
    for special in markdownSpecialCharacters {
        escaped = escaped.replacingOccurrences(of: special, with: "\\\(special)")
    }
    return escaped
}
