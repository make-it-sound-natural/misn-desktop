import Foundation

/// One of the four styles of a rewrite. The raw value is the name that is saved
/// and sent over the method channel.
enum StyleTone: String, CaseIterable {
    case balanced = "Balanced"
    case casual = "Casual"
    case formal = "Formal"
    case concise = "Concise"

    /// The digit of its shortcut, ⌥1 to ⌥4.
    var digit: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}
