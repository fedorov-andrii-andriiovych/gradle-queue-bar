// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "gradle-queue-bar",
    platforms: [.macOS(.v14)],
    targets: [
        // What the app knows, without a user interface.
        .target(name: "QueueCore"),
        .target(name: "BarUI", dependencies: ["QueueCore"]),
        // Only starts the app: a program cannot be imported by another one, such as e2e.
        .executableTarget(name: "GradleQueueBar", dependencies: ["BarUI"]),
        .testTarget(name: "QueueCoreTests", dependencies: ["QueueCore"]),
        .testTarget(name: "BarUITests", dependencies: ["BarUI"]),
        .executableTarget(name: "e2e", dependencies: ["BarUI"], path: "Tests/E2E"),
    ]
)
