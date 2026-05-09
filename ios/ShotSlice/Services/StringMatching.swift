import Foundation

/// String matching utilities for fuzzy keyword detection
enum StringMatching {

    /// Levenshtein edit distance between two strings
    static func levenshteinDistance(_ s1: String, _ s2: String) -> Int {
        let a = Array(s1), b = Array(s2)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        var dp = [[Int]](repeating: [Int](repeating: 0, count: b.count + 1), count: a.count + 1)

        for i in 0...a.count { dp[i][0] = i }
        for j in 0...b.count { dp[0][j] = j }

        for i in 1...a.count {
            for j in 1...b.count {
                if a[i-1] == b[j-1] {
                    dp[i][j] = dp[i-1][j-1]
                } else {
                    dp[i][j] = 1 + min(dp[i-1][j], dp[i][j-1], dp[i-1][j-1])
                }
            }
        }
        return dp[a.count][b.count]
    }

    /// Check if two words match phonetically using Double Metaphone
    static func phoneticMatch(_ word1: String, _ word2: String) -> Bool {
        let codes1 = doubleMetaphone(word1)
        let codes2 = doubleMetaphone(word2)

        // Match if any primary or alternate codes match
        if codes1.primary == codes2.primary { return true }
        if let alt2 = codes2.alternate, codes1.primary == alt2 { return true }
        if let alt1 = codes1.alternate, alt1 == codes2.primary { return true }
        if let alt1 = codes1.alternate, let alt2 = codes2.alternate, alt1 == alt2 { return true }

        return false
    }

    // MARK: - Double Metaphone Implementation

    /// Simplified Double Metaphone encoding for phonetic matching
    /// Returns primary and optional alternate encodings
    private static func doubleMetaphone(_ input: String) -> (primary: String, alternate: String?) {
        let word = input.uppercased()
        guard !word.isEmpty else { return ("", nil) }

        var primary = ""
        var alternate = ""
        let chars = Array(word)
        let length = chars.count
        var current = 0

        // Skip silent letters at start
        if hasPrefix(chars, ["GN", "KN", "PN", "WR", "PS"]) {
            current += 1
        }

        // Initial 'X' is pronounced 'Z'
        if chars[0] == "X" {
            primary += "S"
            alternate += "S"
            current += 1
        }

        while current < length && primary.count < 4 {
            let char = chars[current]

            switch char {
            case "A", "E", "I", "O", "U":
                // Vowels only matter at the beginning
                if current == 0 {
                    primary += "A"
                    alternate += "A"
                }
                current += 1

            case "B":
                primary += "P"
                alternate += "P"
                current += charAt(chars, current + 1) == "B" ? 2 : 1

            case "C":
                let (p, a, skip) = handleC(chars, current, length)
                primary += p
                alternate += a
                current += skip

            case "D":
                let (p, a, skip) = handleD(chars, current, length)
                primary += p
                alternate += a
                current += skip

            case "F":
                primary += "F"
                alternate += "F"
                current += charAt(chars, current + 1) == "F" ? 2 : 1

            case "G":
                let (p, a, skip) = handleG(chars, current, length)
                primary += p
                alternate += a
                current += skip

            case "H":
                // H is silent between vowels
                if isVowel(charAt(chars, current - 1)) && isVowel(charAt(chars, current + 1)) {
                    current += 1
                } else if current == 0 || isVowel(charAt(chars, current - 1)) {
                    primary += "H"
                    alternate += "H"
                    current += 1
                } else {
                    current += 1
                }

            case "J":
                primary += "J"
                alternate += "J"
                current += charAt(chars, current + 1) == "J" ? 2 : 1

            case "K":
                primary += "K"
                alternate += "K"
                current += charAt(chars, current + 1) == "K" ? 2 : 1

            case "L":
                primary += "L"
                alternate += "L"
                current += charAt(chars, current + 1) == "L" ? 2 : 1

            case "M":
                primary += "M"
                alternate += "M"
                current += charAt(chars, current + 1) == "M" ? 2 : 1

            case "N":
                primary += "N"
                alternate += "N"
                current += charAt(chars, current + 1) == "N" ? 2 : 1

            case "P":
                if charAt(chars, current + 1) == "H" {
                    primary += "F"
                    alternate += "F"
                    current += 2
                } else {
                    primary += "P"
                    alternate += "P"
                    current += charAt(chars, current + 1) == "P" ? 2 : 1
                }

            case "Q":
                primary += "K"
                alternate += "K"
                current += charAt(chars, current + 1) == "Q" ? 2 : 1

            case "R":
                primary += "R"
                alternate += "R"
                current += charAt(chars, current + 1) == "R" ? 2 : 1

            case "S":
                let (p, a, skip) = handleS(chars, current, length)
                primary += p
                alternate += a
                current += skip

            case "T":
                let (p, a, skip) = handleT(chars, current, length)
                primary += p
                alternate += a
                current += skip

            case "V":
                primary += "F"
                alternate += "F"
                current += charAt(chars, current + 1) == "V" ? 2 : 1

            case "W":
                // W followed by vowel
                if isVowel(charAt(chars, current + 1)) {
                    primary += "A"
                    alternate += "A"
                }
                current += 1

            case "X":
                primary += "KS"
                alternate += "KS"
                current += charAt(chars, current + 1) == "X" ? 2 : 1

            case "Y":
                if isVowel(charAt(chars, current + 1)) {
                    primary += "A"
                    alternate += "A"
                }
                current += 1

            case "Z":
                primary += "S"
                alternate += "S"
                current += charAt(chars, current + 1) == "Z" ? 2 : 1

            default:
                current += 1
            }
        }

        return (primary, primary != alternate ? alternate : nil)
    }

    private static func charAt(_ chars: [Character], _ index: Int) -> Character? {
        guard index >= 0 && index < chars.count else { return nil }
        return chars[index]
    }

    private static func isVowel(_ char: Character?) -> Bool {
        guard let c = char else { return false }
        return "AEIOU".contains(c)
    }

    private static func hasPrefix(_ chars: [Character], _ prefixes: [String]) -> Bool {
        let word = String(chars)
        return prefixes.contains { word.hasPrefix($0) }
    }

    private static func substringAt(_ chars: [Character], _ start: Int, _ length: Int) -> String {
        guard start >= 0 && start < chars.count else { return "" }
        let end = min(start + length, chars.count)
        return String(chars[start..<end])
    }

    private static func handleC(_ chars: [Character], _ current: Int, _ length: Int) -> (String, String, Int) {
        let next = charAt(chars, current + 1)

        // CH
        if next == "H" {
            return ("X", "X", 2)
        }
        // CI, CE, CY -> S
        if next == "I" || next == "E" || next == "Y" {
            return ("S", "S", 2)
        }
        // CK
        if next == "K" {
            return ("K", "K", 2)
        }

        return ("K", "K", 1)
    }

    private static func handleD(_ chars: [Character], _ current: Int, _ length: Int) -> (String, String, Int) {
        // DG -> J (as in "edge")
        if charAt(chars, current + 1) == "G" {
            let afterG = charAt(chars, current + 2)
            if afterG == "E" || afterG == "I" || afterG == "Y" {
                return ("J", "J", 3)
            }
        }

        return ("T", "T", charAt(chars, current + 1) == "D" ? 2 : 1)
    }

    private static func handleG(_ chars: [Character], _ current: Int, _ length: Int) -> (String, String, Int) {
        let next = charAt(chars, current + 1)

        // GH
        if next == "H" {
            // GH at end or before consonant is silent
            if current + 2 >= length || !isVowel(charAt(chars, current + 2)) {
                return ("", "", 2)
            }
            return ("K", "K", 2)
        }

        // GN, GM at end
        if (next == "N" || next == "M") && current + 2 >= length {
            return ("", "", 2)
        }

        // GI, GE, GY -> J
        if next == "I" || next == "E" || next == "Y" {
            return ("J", "K", 2)  // Primary J, alternate K
        }

        return ("K", "K", next == "G" ? 2 : 1)
    }

    private static func handleS(_ chars: [Character], _ current: Int, _ length: Int) -> (String, String, Int) {
        let next = charAt(chars, current + 1)

        // SH
        if next == "H" {
            return ("X", "X", 2)
        }

        // SIO, SIA -> X
        if next == "I" {
            let afterI = charAt(chars, current + 2)
            if afterI == "O" || afterI == "A" {
                return ("X", "X", 3)
            }
        }

        // SC
        if next == "C" {
            let afterC = charAt(chars, current + 2)
            if afterC == "H" {
                return ("X", "X", 3)
            }
            if afterC == "I" || afterC == "E" || afterC == "Y" {
                return ("S", "S", 3)
            }
            return ("SK", "SK", 3)
        }

        return ("S", "S", next == "S" ? 2 : 1)
    }

    private static func handleT(_ chars: [Character], _ current: Int, _ length: Int) -> (String, String, Int) {
        let next = charAt(chars, current + 1)

        // TH
        if next == "H" {
            return ("0", "T", 2)  // 0 represents TH sound, T as alternate
        }

        // TIO, TIA -> X
        if next == "I" {
            let afterI = charAt(chars, current + 2)
            if afterI == "O" || afterI == "A" {
                return ("X", "X", 3)
            }
        }

        // TCH
        if next == "C" && charAt(chars, current + 2) == "H" {
            return ("X", "X", 3)
        }

        return ("T", "T", next == "T" ? 2 : 1)
    }
}
