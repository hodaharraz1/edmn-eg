import Foundation

/// The two sections of the ads board, spelled as the server spells them. The slug is what the browse endpoint takes; the
/// label comes from the taxonomy, never from this file, because the server owns the category names.
public enum ClassifiedsSection: String, CaseIterable, Sendable {
    case vehicles
    case realEstate = "real-estate"
}
