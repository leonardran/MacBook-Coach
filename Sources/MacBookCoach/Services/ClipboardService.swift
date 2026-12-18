import AppKit
import Foundation

/// Maakt geplakte tekst schoon: geen opmaakresten, dubbele spaties of
/// rare tekens meer.
enum ClipboardService {
    struct Result {
        let before: Int
        let after: Int
        let succeeded: Bool
    }

    static func cleanPasteboard() -> Result {
        let pasteboard = NSPasteboard.general
        guard let original = pasteboard.string(forType: .string) else {
            return Result(before: 0, after: 0, succeeded: false)
        }
        let cleaned = cleanText(original)
        pasteboard.clearContents()
        pasteboard.setString(cleaned, forType: .string)
        return Result(before: original.count, after: cleaned.count, succeeded: true)
    }

    static func cleanText(_ input: String) -> String {
        var text = input.precomposedStringWithCanonicalMapping

        // Regeleindes normaliseren.
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")

        // "Gekke" typografie terug naar gewone tekens.
        let replacements: [String: String] = [
            "\u{00A0}": " ", "\u{2007}": " ", "\u{2009}": " ", "\u{200A}": " ",
            "\u{202F}": " ", "\u{3000}": " ", "\u{200B}": "", "\u{200C}": "",
            "\u{200D}": "", "\u{FEFF}": "", "\u{00AD}": "",
            "\u{201C}": "\"", "\u{201D}": "\"", "\u{201E}": "\"", "\u{201F}": "\"",
            "\u{2018}": "'", "\u{2019}": "'", "\u{201A}": "'",
            "\u{2013}": "-", "\u{2014}": "-", "\u{2212}": "-",
            "\u{2026}": "...", "\u{00B7}": " "
        ]
        for (key, value) in replacements {
            text = text.replacingOccurrences(of: key, with: value)
        }

        // Controle- en onzichtbare tekens weg (behalve regeleinde en tab).
        text = String(text.unicodeScalars.filter { scalar in
            if scalar == "\n" || scalar == "\t" { return true }
            let value = scalar.value
            if value < 0x20 || value == 0x7F { return false }
            if (0x2000...0x200F).contains(value) { return false }
            if (0x2028...0x202F).contains(value) { return false }
            if (0xFE00...0xFE0F).contains(value) { return false }
            if value == 0xFEFF { return false }
            return true
        })

        // Tabs en dubbele spaties samenvoegen, regels trimmen.
        text = text.replacingOccurrences(of: "\t", with: " ")
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            var value = String(line)
            while value.contains("  ") {
                value = value.replacingOccurrences(of: "  ", with: " ")
            }
            return value.trimmingCharacters(in: .whitespaces)
        }

        text = lines.joined(separator: "\n")
        while text.contains("\n\n\n") {
            text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
