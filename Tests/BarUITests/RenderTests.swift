import AppKit
import QueueCore
import SwiftUI
import Testing

@testable import BarUI

/// Draws every state. With SCREENSHOTS=<directory> the pictures are kept: `make screenshots`.
@MainActor
struct RenderTests {
    static let output = """
        > Task :cart:compileKotlin
        > Task :cart:test

        CartTest > total_of_an_empty_cart() PASSED
        CartTest > discount_is_applied_once() FAILED
            java.lang.AssertionError: expected:<90> but was:<81>

        2 tests completed, 1 failed

        """

    private func draw(_ name: String, _ view: some View, size: NSSize? = nil, dark: Bool = false) async throws {
        let window = NSWindow(contentRect: NSRect(x: -9000, y: -9000, width: 440, height: 300), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.close() }
        // The list tells its height only after the first layout, and a window reads its file.
        for _ in 0..<4 {
            window.setContentSize(size ?? host.fittingSize)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
        }
        let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: picture)
        #expect(host.bounds.height > 40)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOTS"] {
            try picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
    }

    private func panel(_ model: AppModel) -> some View { PanelView(model: model) { _ in } }

    @Test func thePanel() async throws {
        let full = Samples.snapshot(jobs: Samples.active, finished: Samples.finished)
        try await draw("panel-light", panel(Samples.model(full)))
        try await draw("panel-dark", panel(Samples.model(full)), dark: true)
        try await draw("panel-empty", panel(Samples.model(Samples.snapshot(jobs: "", cpu: 12, battery: true))))
        try await draw("panel-starting", panel(Samples.model(nil, .starting)))
        try await draw("panel-not-found", panel(Samples.model(nil, .notFound)))
        try await draw("panel-too-old", panel(Samples.model(nil, .tooOld)))
        try await draw("panel-lost-connection", panel(Samples.model(full, .failed("gradleq watch ended with code 1"))))

        let trouble = Samples.model(Samples.snapshot(jobs: [
            Samples.job(50, "running", "./gradlew check", "shop", ago: 700, lost: true),
            Samples.job(51, "running", "./gradlew " + String(repeating: ":a-very-long-module:test ", count: 9),
                        String(repeating: "deep/", count: 20) + "end", ago: 5, owner: "agent-1"),
            Samples.job(52, "running", "./gradlew build", "library", ago: 5),
        ].joined(separator: ",")))
        trouble.cancelling = [51]
        trouble.cancelErrors = [52: "job 52 did not end"]
        try await draw("panel-trouble", panel(trouble))
    }

    @Test func theOutput() async throws {
        let file = NSTemporaryDirectory() + "gqb-output-\(UUID().uuidString)"
        try Self.output.write(toFile: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: file) }
        let size = NSSize(width: 720, height: 320)
        for (name, path, state) in [("output", file, "running"), ("output-gone", "/nonexistent", "failed"),
                                    ("output-queued", "/dev/null", "queued")] {
            let snapshot = Samples.snapshot(jobs: Samples.job(41, state, "./gradlew :cart:test", "shop", ago: 65, output: path))
            let view = OutputView(model: Samples.model(snapshot), job: snapshot.jobs[0]).frame(width: size.width, height: size.height)
            try await draw(name, view, size: size)
        }
    }

    @Test func theMenuBar() throws {
        let busy = Badge(.live, Samples.snapshot(jobs: Samples.active))
        #expect(busy.text == "Gradle queue: 2 running, 1 paused, 2 queued")
        let idle = Badge(.live, Samples.snapshot(jobs: ""))
        #expect(idle.text == "Gradle queue: no builds")
        let lost = Badge(.notFound, Samples.snapshot(jobs: Samples.active))
        #expect(lost.text == "Gradle queue: no connection")
        #expect(busy != idle && idle != lost)
        for (name, badge) in [("bar-busy", busy), ("bar-idle", idle), ("bar-lost", lost)] {
            let image = badge.image()
            #expect(image.isTemplate && image.size.width > 10 && image.size.height <= 22)
            if let dir = ProcessInfo.processInfo.environment["SCREENSHOTS"], let data = image.tiffRepresentation {
                try NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
            }
        }
    }
}
