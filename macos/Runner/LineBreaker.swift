import Cocoa

/// Finds the places where a text goes on in the next line.
struct LineBreaker {
    private let text: NSString
    private let typesetter: CTTypesetter

    init(_ text: String, font: NSFont, isRightToLeft: Bool = false) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.baseWritingDirection = isRightToLeft ? .rightToLeft : .natural
        self.text = text as NSString
        typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .paragraphStyle: paragraph,
                .colorFromContext: true
            ]
        ))
    }

    /// As few lines as possible, and these as short as possible.
    func balanced(in width: CGFloat) -> [CTLine] {
        let count = full(in: width).count
        var tooNarrow = widestWord(upTo: width)
        var enough = width
        while enough - tooNarrow > 0.5 {
            let middle = (tooNarrow + enough) / 2
            if full(in: middle).count > count { tooNarrow = middle } else { enough = middle }
        }
        return full(in: enough).map(line)
    }

    /// Full lines. A word that would stand alone in the last one gets the word
    /// before it as company, if both fit there.
    func tidy(in width: CGFloat) -> [CTLine] {
        var ranges = full(in: width)
        if ranges.count > 1 {
            let last = ranges.removeLast()
            let above = ranges.removeLast()
            var start = isOneWord(last) ? startOfLastWord(in: above) : last.location
            if line(NSRange(start..<NSMaxRange(last))).width > width {
                start = last.location
            }
            ranges.append(NSRange(above.location..<start))
            ranges.append(NSRange(start..<NSMaxRange(last)))
        }
        return ranges.map(line)
    }

    /// The space before a break is not a part of the line: Arabic would end
    /// short of the right edge.
    private func line(_ range: NSRange) -> CTLine {
        var length = range.length
        while length > 1, text.character(at: range.location + length - 1) == Self.space {
            length -= 1
        }
        return CTTypesetterCreateLine(
            typesetter,
            CFRange(location: range.location, length: length)
        )
    }

    private func full(in width: CGFloat) -> [NSRange] {
        var ranges: [NSRange] = []
        var start = 0
        while start < text.length {
            let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(width)))
            ranges.append(NSRange(location: start, length: count))
            start += count
        }
        return ranges
    }

    /// The width of the widest word that fits into a line of `width`: a narrower
    /// line would break it apart.
    private func widestWord(upTo width: CGFloat) -> CGFloat {
        var widest: CGFloat = 0
        var start = 0
        for word in (text as String).components(separatedBy: " ") {
            let length = (word as NSString).length
            if length > 0 {
                let wide = line(NSRange(location: start, length: length)).width
                if wide <= width { widest = max(widest, wide) }
            }
            start += length + 1
        }
        return widest
    }

    /// Chinese and Japanese break inside a sentence without spaces: there a line
    /// does not begin with a word.
    private func isOneWord(_ range: NSRange) -> Bool {
        text.character(at: range.location - 1) == Self.space
            && !text.substring(with: range).trimmingCharacters(in: .whitespaces).contains(" ")
    }

    /// The end of the range if there is only one word in it.
    private func startOfLastWord(in range: NSRange) -> Int {
        let words = NSRange(location: range.location, length: range.length - 1)
        let gap = text.range(of: " ", options: .backwards, range: words)
        return gap.location == NSNotFound ? NSMaxRange(range) : NSMaxRange(gap)
    }

    private static let space = unichar(0x20)
}
