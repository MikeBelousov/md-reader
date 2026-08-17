import AppKit

enum MarkdownSyntaxHighlighter {
    private struct Rule {
        let expression: NSRegularExpression
        let attributes: [NSAttributedString.Key: Any]

        init(_ pattern: String, options: NSRegularExpression.Options = [], attributes: [NSAttributedString.Key: Any]) {
            expression = try! NSRegularExpression(pattern: pattern, options: options)
            self.attributes = attributes
        }
    }

    static func apply(to textStorage: NSTextStorage) {
        let fullRange = NSRange(location: 0, length: textStorage.length)
        let baseFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        textStorage.beginEditing()
        textStorage.setAttributes([
            .font: baseFont,
            .foregroundColor: NSColor.labelColor
        ], range: fullRange)

        for rule in rules {
            rule.expression.enumerateMatches(in: textStorage.string, range: fullRange) { match, _, _ in
                guard let match else { return }
                textStorage.addAttributes(rule.attributes, range: match.range)
            }
        }
        textStorage.endEditing()
    }

    private static let rules: [Rule] = [
        Rule(
            #"^#{1,6}\s.*$"#,
            options: [.anchorsMatchLines],
            attributes: [
                .foregroundColor: NSColor.systemBlue,
                .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .semibold)
            ]
        ),
        Rule(
            #"^\s*(?:[-+*]|\d+\.)\s"#,
            options: [.anchorsMatchLines],
            attributes: [.foregroundColor: NSColor.systemPurple]
        ),
        Rule(
            #"^\s*>+\s?"#,
            options: [.anchorsMatchLines],
            attributes: [.foregroundColor: NSColor.systemGreen]
        ),
        Rule(
            #"`{1,3}[^`]*`{1,3}"#,
            options: [.dotMatchesLineSeparators],
            attributes: [.foregroundColor: NSColor.systemOrange]
        ),
        Rule(
            #"!?\[[^\]]*\]\([^\)]*\)"#,
            attributes: [.foregroundColor: NSColor.systemTeal]
        ),
        Rule(
            #"(?:\*\*|__|\*|_|~~)"#,
            attributes: [.foregroundColor: NSColor.systemPink]
        ),
        Rule(
            #"^---$"#,
            options: [.anchorsMatchLines],
            attributes: [.foregroundColor: NSColor.tertiaryLabelColor]
        )
    ]
}
