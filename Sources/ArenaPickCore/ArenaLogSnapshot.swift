import Foundation

public enum ArenaLogSnapshot {
    public static func latestDraftID(in log: String) -> String? {
        let pattern = #"DraftManager\.OnBegin\s*-\s*(?:Got new draft deck with ID:|Re-draft after loss for deck ID:)\s*(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = log as NSString
        guard let match = regex.matches(in: log, range: NSRange(location: 0, length: ns.length)).last else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    /// Ordered IDs from the latest ordinary three-slot draft offer in Arena.log.
    /// Multi-card bucket options are left to the visual recognizer for now.
    public static func latestOffer(in log: String) -> [String]? {
        let begin = try! NSRegularExpression(
            pattern: #"DraftManager\.OnChoices(?:AndContents)?\(\)?\s*-\s*(?:Begin|New).*choices"#,
            options: [.caseInsensitive])
        let option = try! NSRegularExpression(
            pattern: #"DraftManager\.OnChoices(?:AndContents)?\(\)?\s*-\s*option=(\d+).*?cardId=([A-Za-z0-9_]+)"#,
            options: [.caseInsensitive])
        let chosen = try! NSRegularExpression(pattern: #"Client chooses:"#, options: [.caseInsensitive])
        var current: [Int: [String]]?
        for line in log.split(separator: "\n") {
            let text = String(line)
            let range = NSRange(text.startIndex..., in: text)
            if begin.firstMatch(in: text, range: range) != nil {
                current = [:]
            } else if chosen.firstMatch(in: text, range: range) != nil {
                current = nil
            } else if let match = option.firstMatch(in: text, range: range), current != nil,
                      let slot = Int((text as NSString).substring(with: match.range(at: 1))) {
                current?[slot, default: []].append((text as NSString).substring(with: match.range(at: 2)))
            }
        }
        guard let current, Set(current.keys) == Set([0, 1, 2]),
              current.values.allSatisfy({ $0.count == 1 }) else { return nil }
        return (0...2).compactMap { current[$0]?.first }
    }

    /// Card IDs explicitly picked so the live deck can advance between visible
    /// draft screens when the game omits a full contents dump.
    public static func pickedCardIDs(in log: String) -> [String] {
        let regex = try! NSRegularExpression(
            pattern: #"Client chooses:\s*.+?\(([A-Za-z0-9_]+)\)"#,
            options: [.caseInsensitive])
        let lines = log.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let draftStart = lines.lastIndex(where: { $0.contains("DraftManager.OnBegin") }) else { return [] }
        let currentDraft = lines[draftStart...].joined(separator: "\n")
        let ns = currentDraft as NSString
        return regex.matches(in: currentDraft, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            let id = ns.substring(with: match.range(at: 1))
            return id.hasPrefix("HERO_") ? nil : id
        }
    }

    public static func heroClass(in log: String) -> String? {
        let pattern = #"DraftManager\.OnChosen\(\): hero=HERO_(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = log as NSString
        let matches = regex.matches(in: log, range: NSRange(location: 0, length: ns.length))
        guard let match = matches.last, let number = Int(ns.substring(with: match.range(at: 1))) else { return nil }
        let classes = ["warrior", "shaman", "rogue", "paladin", "hunter", "druid",
                       "warlock", "mage", "priest", "demon-hunter", "death-knight"]
        return classes.indices.contains(number - 1) ? classes[number - 1] : nil
    }

    /// Returns the most recent complete-looking draft contents dump in a log tail.
    public static func latest(in log: String) -> [String]? {
        let header = "DraftManager.OnChoicesAndContents - Draft Deck ID:"
        let item = try! NSRegularExpression(
            pattern: #"DraftManager\.OnChoicesAndContents - Draft deck contains card ([A-Za-z0-9_]+)"#)
        var current: [String]?
        for line in log.split(separator: "\n") {
            let text = String(line)
            if text.contains(header) {
                current = []
            } else if current != nil {
                let ns = text as NSString
                if let match = item.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                    current?.append(ns.substring(with: match.range(at: 1)))
                }
            }
        }
        return current
    }
}
