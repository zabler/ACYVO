import Foundation

/// Text search over titles and locations; ignores case and accents.
public enum Search {
    public static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits a query into words; every word has to match.
    public static func tokens(_ query: String) -> [String] {
        normalize(query)
            .split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" })
            .map(String.init)
    }

    public static func matches(_ item: CalendarItem, tokens: [String]) -> Bool {
        guard !tokens.isEmpty else { return true }
        let haystack = normalize(item.title + " " + (item.location ?? ""))
        return tokens.allSatisfy { haystack.contains($0) }
    }

    /// IDs of matching items, or `nil` when the query is empty (search inactive).
    public static func matchingIDs(in items: [CalendarItem], query: String) -> Set<String>? {
        let words = tokens(query)
        guard !words.isEmpty else { return nil }
        var result = Set<String>()
        for item in items where matches(item, tokens: words) {
            result.insert(item.id)
        }
        return result
    }
}
