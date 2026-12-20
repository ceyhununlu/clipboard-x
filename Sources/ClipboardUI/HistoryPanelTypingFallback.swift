import ClipboardCore
import Foundation

/// Applies search typing to the model when the search field is not yet first
/// responder (focus lands a beat after the panel opens).
///
/// Once the field is focused, events must pass through so the system caret,
/// selection, and IME behave normally.
enum HistoryPanelTypingFallback {
    /// - Returns: `true` when the event was applied to the query and should be
    ///   consumed by the panel key monitor.
    static func apply(
        keyCode: UInt16,
        characters: String?,
        command: Bool,
        control: Bool,
        option: Bool,
        searchFieldFocused: Bool,
        append: (String) -> Void,
        deleteBackward: () -> Void
    ) -> Bool {
        guard !searchFieldFocused else { return false }
        guard !command, !control, !option else { return false }

        if keyCode == VirtualKey.delete {
            deleteBackward()
            return true
        }

        guard let characters, !characters.isEmpty else { return false }
        guard characters.unicodeScalars.allSatisfy(isTypedText) else { return false }
        append(characters)
        return true
    }

    /// Whether a scalar is something the user typed, as opposed to a key that
    /// only *reports* a character. Arrows, Home/End, forward delete and the
    /// F-keys arrive with invisible private-use scalars (`NSUpArrowFunctionKey`
    /// is U+F700, and so on); appending one to the query would silently filter
    /// the list down to nothing.
    private static func isTypedText(_ scalar: Unicode.Scalar) -> Bool {
        !CharacterSet.controlCharacters.contains(scalar) && !functionKeyScalars.contains(scalar.value)
    }

    /// The range AppKit reserves for function-key characters.
    private static let functionKeyScalars: ClosedRange<UInt32> = 0xF700...0xF8FF
}
