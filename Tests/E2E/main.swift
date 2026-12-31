import AppKit
import QueueCore

@testable import BarUI

// The whole app with a real gradleq and a queue of its own: `make e2e GRADLEQ=<path>`. Not one of the tests of
// `swift test`: windows need the event loop of an application. They show up for a moment.

struct Failure: Error { var what: String }

@MainActor func until(_ what: String, _ check: () -> Bool) async throws {
    for _ in 0..<300 {
        if check() {
            print("ok   \(what)")
            return
        }
        try await Task.sleep(for: .milliseconds(50))
    }
    throw Failure(what: what)
}

@MainActor func textView(in view: NSView?) -> NSTextView? {
    guard let view else { return nil }
    return view as? NSTextView ?? view.subviews.lazy.compactMap(textView).first
}

@MainActor func scenario(_ gradleq: Gradleq, _ home: String) async throws {
    let submit = gradleq.process(["submit", "-C", home + "/project", "--", "/bin/sh", "-c", "echo hello; sleep 2; echo again; sleep 120"])
    submit.standardOutput = FileHandle.nullDevice
    try submit.run()
    submit.waitUntilExit()

    let settings = UserDefaults(suiteName: "gradle-queue-bar-e2e")!
    defer { settings.removePersistentDomain(forName: "gradle-queue-bar-e2e") }
    settings.set(gradleq.path, forKey: "gradleq")
    settings.set(1, forKey: "interval")
    let model = AppModel(settings: settings)
    let app = AppDelegate(model: model)
    app.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
    defer { model.stop() }

    try await until("the menu bar counts the running job") { app.item?.button?.toolTip == "Gradle queue: 1 running" }
    app.item?.button?.performClick(nil)
    try await until("a click opens the panel") { app.popover.isShown && app.popover.contentSize.height > 200 }
    app.item?.button?.performClick(nil)
    try await until("another click closes it") { app.popover.contentViewController == nil }

    guard let job = model.job(1) else { throw Failure(what: "job 1") }
    app.showOutput(of: job)
    try await until("the window shows the output") { textView(in: app.windows[1]?.contentView)?.string.hasPrefix("hello\n") == true }
    try await until("and what comes later") { textView(in: app.windows[1]?.contentView)?.string == "hello\nagain\n" }
    model.cancel(1)
    try await until("the job is cancelled") { model.snapshot?.finished.first?.state == .cancelled && model.snapshot?.jobs == [] }
    try await until("without an error") { model.cancelling.isEmpty && model.cancelErrors.isEmpty }
    try await until("the menu bar is idle") { app.item?.button?.toolTip == "Gradle queue: no builds" }
    app.windows[1]?.close()
    try await until("the window is closed") { app.windows.isEmpty }
}

guard let path = ProcessInfo.processInfo.environment["GRADLEQ"], FileManager.default.isExecutableFile(atPath: path) else {
    print("GRADLEQ must be the path of a gradleq")
    exit(2)
}
let home = NSTemporaryDirectory() + "gqb-e2e-" + UUID().uuidString
try FileManager.default.createDirectory(atPath: home + "/project", withIntermediateDirectories: true)
try "10 40\n".write(toFile: home + "/load", atomically: true, encoding: .utf8)
try #"{"fake_load": "\#(home)/load", "settle_seconds": 1}"#.write(toFile: home + "/config.json", atomically: true, encoding: .utf8)
setenv("GRADLEQ_HOME", home, 1)

NSApplication.shared.setActivationPolicy(.accessory)
Task { @MainActor in
    var code: Int32 = 0
    do {
        try await scenario(Gradleq(path: path), home)
    } catch {
        print("FAILED \(error)")
        code = 1
        _ = await Gradleq(path: path).cancel(1)
    }
    try? FileManager.default.removeItem(atPath: home)
    exit(code)
}
NSApplication.shared.run()
