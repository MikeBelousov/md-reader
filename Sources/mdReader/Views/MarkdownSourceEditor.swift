import AppKit
import SwiftUI

struct MarkdownSourceEditor: NSViewRepresentable {
    @Binding var text: String
    let searchRequest: SearchRequest

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.textContainerInset = NSSize(width: 18, height: 18)
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        textView.string = text
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(
            width: 0,
            height: CGFloat.greatestFiniteMagnitude
        )

        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.applyHighlighting()
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }

        if textView.string != text {
            let selection = textView.selectedRange()
            textView.string = text
            let textLength = (textView.string as NSString).length
            let location = min(selection.location, textLength)
            let length = min(selection.length, textLength - location)
            textView.setSelectedRange(NSRange(location: location, length: length))
            context.coordinator.applyHighlighting()
        }

        if context.coordinator.lastSearchSequence != searchRequest.sequence {
            context.coordinator.lastSearchSequence = searchRequest.sequence
            context.coordinator.find(searchRequest)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding private var text: String
        weak var textView: NSTextView?
        var lastSearchSequence = -1

        init(text: Binding<String>) {
            _text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            text = textView.string
            applyHighlighting()
        }

        func applyHighlighting() {
            guard let textStorage = textView?.textStorage else { return }
            MarkdownSyntaxHighlighter.apply(to: textStorage)
        }

        func find(_ request: SearchRequest) {
            guard let textView, !request.query.isEmpty else { return }

            let source = textView.string as NSString
            let fullRange = NSRange(location: 0, length: source.length)
            let selected = textView.selectedRange()
            let options: NSString.CompareOptions = request.direction == .backward ? [.caseInsensitive, .backwards] : [.caseInsensitive]
            let startRange: NSRange

            if request.direction == .forward {
                startRange = NSRange(location: NSMaxRange(selected), length: max(0, fullRange.length - NSMaxRange(selected)))
            } else {
                startRange = NSRange(location: 0, length: selected.location)
            }

            var match = source.range(of: request.query, options: options, range: startRange)
            if match.location == NSNotFound {
                match = source.range(of: request.query, options: options, range: fullRange)
            }

            guard match.location != NSNotFound else { return }
            textView.setSelectedRange(match)
            textView.scrollRangeToVisible(match)
            textView.window?.makeFirstResponder(textView)
        }
    }
}
