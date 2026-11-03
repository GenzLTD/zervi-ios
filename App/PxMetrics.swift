// Spacing, type, radius, and motion from tokens.v1.json.
// gen_tokens.py emits colors only; these scalars match the same contract.
import CoreGraphics

enum PxSpace {
    static let s2: CGFloat = 4
    static let s3: CGFloat = 8
    static let s4: CGFloat = 12
    static let s5: CGFloat = 16
    static let s6: CGFloat = 20
    static let s8: CGFloat = 32
    static let s10: CGFloat = 48
}

enum PxType {
    static let h2: CGFloat = 16
    static let bodySm: CGFloat = 13
    static let micro: CGFloat = 11
}

enum PxRadius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

enum PxMotion {
    static let shimmer: Double = 1.4
}
