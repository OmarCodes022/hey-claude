import CoreGraphics

/// Whether the screen is locked. Then somebody else may be talking.
enum Lock {
    nonisolated(unsafe) static var isPretended: Bool?  // for tests
    static var isOn: Bool { isPretended ?? (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
}
