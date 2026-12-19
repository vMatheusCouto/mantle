/// The visual state of the notch surface.
public enum NotchPresentation: Sendable, Hashable {
    /// Matches the hardware notch exactly; nothing is shown.
    case idle
    /// The notch widens horizontally to show a compact activity.
    case compact
    /// A brief, non-interactive expansion announcing a change.
    case peek
    /// The full panel with modules and controls.
    case expanded
    /// Files are dragged to the notch, which shows them.
    case files
}
