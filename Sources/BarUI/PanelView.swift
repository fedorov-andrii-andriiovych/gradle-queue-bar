import AppKit
import QueueCore
import SwiftUI
import UniformTypeIdentifiers

/// What opens under the menu bar item.
struct PanelView: View {
    @Bindable var model: AppModel
    let open: (Job) -> Void
    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.connection != .live && model.connection != .starting {
                ConnectionView(model: model)
                Divider()
            }
            if let snapshot = model.snapshot {
                VStack(alignment: .leading, spacing: 10) {
                    LoadChart(history: model.history, snapshot: snapshot, live: model.connection == .live)
                    BudgetView(snapshot: snapshot)
                }
                .padding(12)
                .opacity(model.connection == .live ? 1 : 0.5)
                Divider()
                jobs(snapshot)
                Divider()
            } else if model.connection == .starting {
                ProgressView("Reading the queue").controlSize(.small).frame(maxWidth: .infinity).padding(24)
                Divider()
            }
            footer
        }
        .frame(width: 440)
    }

    private func jobs(_ snapshot: Snapshot) -> some View {
        ScrollView {
            // Times go on between two lines of a long interval; without a connection they stand still.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let now = model.connection == .live ? max(context.date, snapshot.time) : snapshot.time
                VStack(alignment: .leading, spacing: 0) {
                    if snapshot.jobs.isEmpty {
                        Text("No builds in the queue").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(16)
                    }
                    ForEach(snapshot.jobs) { job in JobRow(model: model, job: job, now: now) { open(job) } }
                    if !snapshot.finished.isEmpty {
                        Text("Finished").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(snapshot.finished) { job in JobRow(model: model, job: job, now: now) { open(job) } }
                    }
                }
                .padding(.vertical, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
        }
        .frame(height: min(max(listHeight, 60), 380))
    }

    private var footer: some View {
        HStack {
            Picker("Refresh every", selection: $model.interval) {
                ForEach(AppModel.intervals, id: \.self) { Text("\($0) s").tag($0) }
            }
            .fixedSize()
            .help("A longer interval costs less CPU")
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
        }
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct BudgetView: View {
    let snapshot: Snapshot

    var body: some View {
        let running = snapshot.jobs.filter { $0.state == .running && !$0.serving }.count
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("\(running) of \(snapshot.limits.budget) builds running").fontWeight(.medium)
                if snapshot.onBattery {
                    Label("on battery", systemImage: "battery.50percent").foregroundStyle(.secondary)
                }
            }
            Text("Budget \(snapshot.budget.budget): \(snapshot.budget.why)").foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}

/// Why there is nothing new to see, and what to do about it.
private struct ConnectionView: View {
    let model: AppModel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Style.warning).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).fontWeight(.medium)
                Text(advice).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if model.connection == .notFound {
                    HStack {
                        Link("Install gradle-queue", destination: URL(string: "https://github.com/xelon-ua/gradle-queue#install")!)
                        Button("Choose gradleq…", action: choose).controlSize(.small)
                    }
                    .font(.callout)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        switch model.connection {
        case .notFound: "gradleq was not found"
        case .tooOld: "This gradleq is too old"
        case .tooNew: "This gradleq is newer than the app"
        default: "No connection to the queue"
        }
    }

    private var advice: String {
        switch model.connection {
        case .notFound: "The app looked in ~/.local/bin, /opt/homebrew/bin, /usr/local/bin and ~/.local/share/gradle-queue/bin."
        case .tooOld: "It has no watch command. Update it: git -C ~/.local/share/gradle-queue pull"
        case .tooNew: "Update gradle-queue-bar: git pull, then make install"
        case .failed(let why): "\(why)\nTrying again every 5 seconds. Builds are not affected."
        default: ""
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.message = "Choose the gradleq command"
        panel.showsHiddenFiles = true
        panel.treatsFilePackagesAsDirectories = true
        if panel.runModal() == .OK, let url = panel.url { model.choose(gradleq: url.path) }
    }
}
