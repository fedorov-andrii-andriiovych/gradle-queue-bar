import AppKit
import QueueCore
import SwiftUI

/// What the menu bar shows.
struct Badge: Equatable {
    var running = 0
    var paused = 0
    var queued = 0
    var trouble = false

    @MainActor init(_ connection: AppModel.Connection, _ snapshot: Snapshot?) {
        trouble = connection != .live && connection != .starting
        for job in trouble ? [] : snapshot?.jobs ?? [] {
            switch job.state {
            case .running: running += 1
            case .paused: paused += 1
            default: queued += 1
            }
        }
    }

    /// For the tooltip and for VoiceOver.
    var text: String {
        if trouble { return "Gradle queue: no connection" }
        let counts = [(running, "running"), (paused, "paused"), (queued, "queued")].filter { $0.0 > 0 }
        return "Gradle queue: " + (counts.isEmpty ? "no builds" : counts.map { "\($0.0) \($0.1)" }.joined(separator: ", "))
    }

    /// A template, so the menu bar gives it its colour.
    @MainActor func image() -> NSImage {
        let renderer = ImageRenderer(content: BadgeView(badge: self))
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(systemSymbolName: "hammer", accessibilityDescription: nil)!
        image.isTemplate = true
        return image
    }
}

private struct BadgeView: View {
    let badge: Badge

    var body: some View {
        HStack(spacing: 6) {
            if badge.trouble {
                Image(systemName: "hammer")
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
            } else if badge.running + badge.paused + badge.queued == 0 {
                Image(systemName: "hammer")
            } else {
                count(badge.running, "play.fill")
                count(badge.paused, "pause.fill")
                count(badge.queued, "hourglass")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .frame(height: 18)
        .foregroundStyle(.black)
    }

    @ViewBuilder private func count(_ number: Int, _ symbol: String) -> some View {
        if number > 0 {
            HStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 10))
                Text("\(number)").monospacedDigit()
            }
        }
    }
}
