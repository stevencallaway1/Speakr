import Foundation

/// Rough page position within a document, estimated proportionally from
/// sentence progress rather than tracked exactly — simple and good enough
/// for a "where am I" indicator in the player.
public enum StructuralPosition {
    public static func estimate(currentIndex: Int, sentenceCount: Int, totalUnits: Int) -> Int? {
        guard totalUnits > 0, sentenceCount > 0 else { return nil }
        let clampedIndex = min(max(currentIndex, 0), sentenceCount - 1)
        let unit = 1 + Int(Double(clampedIndex) / Double(sentenceCount) * Double(totalUnits))
        return min(unit, totalUnits)
    }
}
