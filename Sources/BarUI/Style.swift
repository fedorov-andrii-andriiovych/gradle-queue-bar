import AppKit
import QueueCore
import SwiftUI

/// Two series colours that stay apart for colour-blind readers, picked for each appearance, and the colours
/// of states. A state always comes with its icon and its name.
enum Style {
    static let cpu = color(light: 0x257DE0, dark: 0x338CED)
    static let memory = color(light: 0xF47230, dark: 0xE76624)
    /// Not `.secondary`: inside a chart that is a pale shade of a series.
    static let quiet = Color(nsColor: .secondaryLabelColor)
    static let grid = Color(nsColor: .separatorColor)
    static let good = color(light: 0x0A8A1D, dark: 0x0AAC23)
    static let warning = color(light: 0xA86F00, dark: 0xFBB315)
    static let critical = color(light: 0xC92F30, dark: 0xEB6263)

    private static func color(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

    static func icon(_ job: Job) -> (name: String, color: Color) {
        if job.lost == true { return ("questionmark.circle.fill", warning) }
        switch job.state {
        case .running: return (job.serving ? "antenna.radiowaves.left.and.right" : "play.fill", .primary)
        case .paused: return ("pause.fill", warning)
        case .queued: return ("hourglass", .secondary)
        case .succeeded: return ("checkmark.circle.fill", good)
        case .failed: return ("xmark.circle.fill", critical)
        case .cancelled: return ("slash.circle", .secondary)
        }
    }
}
