// AUTO-GENERATED from tokens.v1.json — DO NOT EDIT BY HAND
// version 1.0.0
// Source: design/generated/Tokens.swift (hybrid-A, dark / planetx).
// gen_tokens.py only emits this one theme into Swift. Regenerate there, then replace this file.
import SwiftUI

public extension Color {
    init(pxHex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red:   Double((pxHex >> 16) & 0xFF) / 255,
                  green: Double((pxHex >> 8) & 0xFF) / 255,
                  blue:  Double(pxHex & 0xFF) / 255,
                  opacity: opacity)
    }
}

public enum PxToken {
    /// --px-bg-canvas = #0A0A14
    public static let bgCanvas = Color(pxHex: 0x0A0A14, opacity: 1)
    /// --px-bg-surface = #12121F
    public static let bgSurface = Color(pxHex: 0x12121F, opacity: 1)
    /// --px-bg-elevated = #1A1A2E
    public static let bgElevated = Color(pxHex: 0x1A1A2E, opacity: 1)
    /// --px-bg-inset = #08080F
    public static let bgInset = Color(pxHex: 0x08080F, opacity: 1)
    /// --px-bg-overlay = rgba(0,0,0,0.60)
    public static let bgOverlay = Color(pxHex: 0x000000, opacity: 0.6)
    /// --px-border-subtle = rgba(255,255,255,0.08)
    public static let borderSubtle = Color(pxHex: 0xFFFFFF, opacity: 0.08)
    /// --px-border = #262640
    public static let border = Color(pxHex: 0x262640, opacity: 1)
    /// --px-border-strong = #3A3A5C
    public static let borderStrong = Color(pxHex: 0x3A3A5C, opacity: 1)
    /// --px-border-focus = #A78BFA
    public static let borderFocus = Color(pxHex: 0xA78BFA, opacity: 1)
    /// --px-text-primary = #EDEDF5
    public static let textPrimary = Color(pxHex: 0xEDEDF5, opacity: 1)
    /// --px-text-secondary = #A8A8C2
    public static let textSecondary = Color(pxHex: 0xA8A8C2, opacity: 1)
    /// --px-text-tertiary = #8A8AA8
    public static let textTertiary = Color(pxHex: 0x8A8AA8, opacity: 1)
    /// --px-text-disabled = #5E5E7A
    public static let textDisabled = Color(pxHex: 0x5E5E7A, opacity: 1)
    /// --px-text-inverse = #0A0A14
    public static let textInverse = Color(pxHex: 0x0A0A14, opacity: 1)
    /// --px-signal = #C8FF50
    public static let signal = Color(pxHex: 0xC8FF50, opacity: 1)
    /// --px-signal-on = #0A0A14
    public static let signalOn = Color(pxHex: 0x0A0A14, opacity: 1)
    /// --px-signal-subtle = rgba(200,255,80,0.12)
    public static let signalSubtle = Color(pxHex: 0xC8FF50, opacity: 0.12)
    /// --px-signal-border = rgba(200,255,80,0.32)
    public static let signalBorder = Color(pxHex: 0xC8FF50, opacity: 0.32)
    /// --px-status-success = #C8FF50
    public static let statusSuccess = Color(pxHex: 0xC8FF50, opacity: 1)
    /// --px-status-success-subtle = rgba(200,255,80,0.12)
    public static let statusSuccessSubtle = Color(pxHex: 0xC8FF50, opacity: 0.12)
    /// --px-status-warning = #F5B544
    public static let statusWarning = Color(pxHex: 0xF5B544, opacity: 1)
    /// --px-status-warning-subtle = rgba(245,181,68,0.14)
    public static let statusWarningSubtle = Color(pxHex: 0xF5B544, opacity: 0.14)
    /// --px-status-danger = #FF6B6B
    public static let statusDanger = Color(pxHex: 0xFF6B6B, opacity: 1)
    /// --px-status-danger-subtle = rgba(255,107,107,0.14)
    public static let statusDangerSubtle = Color(pxHex: 0xFF6B6B, opacity: 0.14)
    /// --px-status-info = #64B4FF
    public static let statusInfo = Color(pxHex: 0x64B4FF, opacity: 1)
    /// --px-status-info-subtle = rgba(100,180,255,0.14)
    public static let statusInfoSubtle = Color(pxHex: 0x64B4FF, opacity: 0.14)
    /// --px-status-on-status = #0A0A14
    public static let statusOnStatus = Color(pxHex: 0x0A0A14, opacity: 1)
    /// --px-skeleton-base = rgba(255,255,255,0.06)
    public static let skeletonBase = Color(pxHex: 0xFFFFFF, opacity: 0.06)
    /// --px-skeleton-highlight = rgba(255,255,255,0.12)
    public static let skeletonHighlight = Color(pxHex: 0xFFFFFF, opacity: 0.12)
    /// --px-accent = #A78BFA
    public static let accent = Color(pxHex: 0xA78BFA, opacity: 1)
    /// --px-accent-hover = #B9A2FF
    public static let accentHover = Color(pxHex: 0xB9A2FF, opacity: 1)
    /// --px-accent-on = #0A0A14
    public static let accentOn = Color(pxHex: 0x0A0A14, opacity: 1)
    /// --px-accent-subtle = rgba(167,139,250,0.14)
    public static let accentSubtle = Color(pxHex: 0xA78BFA, opacity: 0.14)
    /// --px-accent-border = rgba(167,139,250,0.36)
    public static let accentBorder = Color(pxHex: 0xA78BFA, opacity: 0.36)
}
