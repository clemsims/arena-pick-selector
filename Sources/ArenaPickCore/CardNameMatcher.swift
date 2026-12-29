import Foundation

public enum CardNameMatcher {
    public static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter { $0.isLetter || $0.isNumber }
            .map { $0 == "0" ? "o" : $0 }
            .map(String.init)
            .joined()
    }

    /// Resolves an OCR string only when it has a single exact or one-edit
    /// candidate. The returned value is the original candidate for lookup.
    public static func bestMatch(_ query: String, candidates: [String]) -> String? {
        let key = normalize(query)
        guard key.count >= 5 else { return nil }
        let exact = candidates.filter { normalize($0) == key }
        if exact.count == 1 { return exact[0] }
        if exact.count > 1 { return nil }
        guard key.count >= 9 else { return nil }
        var matches: [String] = []
        for candidate in candidates where abs(normalize(candidate).count - key.count) <= 1 {
            if editDistanceAtMostOne(key, candidate) == 1 { matches.append(candidate) }
        }
        return matches.count == 1 ? matches[0] : nil
    }

    /// Returns 0 or 1 for an exact or one-edit match. Ambiguous names must still
    /// be rejected by the caller when several card IDs share that distance.
    public static func editDistanceAtMostOne(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(normalize(lhs)), b = Array(normalize(rhs))
        if a == b { return 0 }
        guard abs(a.count - b.count) <= 1 else { return 2 }
        var i = 0, j = 0, edits = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] {
                i += 1
                j += 1
            } else {
                edits += 1
                if edits > 1 { return 2 }
                if a.count > b.count { i += 1 }
                else if b.count > a.count { j += 1 }
                else { i += 1; j += 1 }
            }
        }
        if i < a.count || j < b.count { edits += 1 }
        return edits
    }
}
