import AppKit
import QueueCore
import SwiftUI

/// The window with the output of one job, live.
struct OutputView: View {
    let model: AppModel
    /// As it was when the window opened, or last seen: a finished job is forgotten after 20 others.
    @State var job: Job
    @State private var output = Output()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(12)
            Divider()
            if output.gone {
                message("The output is no longer there. Finished jobs are removed after some days.")
            } else if output.isEmpty {
                message(job.state.isFinished ? "The job printed nothing" : job.state == .queued ? "The job has not started yet"
                    : "Nothing printed yet")
            } else {
                if output.skipped {
                    Text("Only the end is shown. All of it: \(QueueCore.Text.path(job.output))").font(.callout)
                        .foregroundStyle(.secondary).textSelection(.enabled).padding(.horizontal, 12).padding(.vertical, 6)
                    Divider()
                }
                OutputText(output: output)
            }
        }
        .frame(minWidth: 420, minHeight: 260)
        .onChange(of: model.job(job.id)) { _, new in if let new { job = new } }
        .task(id: job.output) {
            var log = LogTail(path: job.output)
            while !Task.isCancelled {
                let ended = job.state.isFinished
                output.read(&log, atEnd: ended)
                if ended || output.gone { return }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity).padding()
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    HStack(spacing: 6) {
                        Image(systemName: Style.icon(job).name).foregroundStyle(Style.icon(job).color).accessibilityHidden(true)
                        Text(QueueCore.Text.state(job)).fontWeight(.medium)
                        Text(QueueCore.Text.duration(job.duration(at: context.date))).foregroundStyle(.secondary)
                        Text(verbatim: QueueCore.Text.note(job)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .monospacedDigit()
                }
                Text(verbatim: job.command.joined(separator: " ")).font(.callout.monospaced()).lineLimit(3)
                Text(verbatim: QueueCore.Text.path(job.dir)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.head)
                if let error = model.cancelErrors[job.id] {
                    Text("Could not cancel: \(error)").font(.callout).foregroundStyle(Style.critical)
                }
            }
            .textSelection(.enabled)
            Spacer()
            if !job.state.isFinished { CancelButton(model: model, job: job) }
        }
    }
}

@MainActor @Observable
final class Output {
    /// More than this is not kept: the text view gets slow.
    static let limit = 4 << 20

    private(set) var isEmpty = true
    private(set) var skipped = false
    private(set) var gone = false
    @ObservationIgnored let text = NSTextStorage()
    @ObservationIgnored weak var view: NSTextView?

    private static let style: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular), .foregroundColor: NSColor.textColor,
    ]

    func read(_ log: inout LogTail, atEnd: Bool) {
        do {
            var new = ""
            repeat {
                new = try log.read(atEnd: atEnd)
                add(new)
            } while atEnd && !new.isEmpty
            if log.skipped != skipped { skipped = log.skipped }
        } catch {
            gone = isEmpty
        }
    }

    /// Stays at the end when the end is in view, and where it is when somebody reads further up.
    private func add(_ new: String) {
        guard !new.isEmpty else { return }
        let follows = view.map { $0.visibleRect.maxY >= $0.bounds.maxY - 20 } ?? true
        text.append(NSAttributedString(string: new, attributes: Output.style))
        if text.length > Output.limit {
            let cut = (text.string as NSString).lineRange(for: NSRange(location: text.length - Output.limit / 2, length: 0)).location
            text.deleteCharacters(in: NSRange(location: 0, length: cut))
            skipped = true
        }
        if isEmpty { isEmpty = false }
        if follows { view?.scrollToEndOfDocument(nil) }
    }
}

private struct OutputText: NSViewRepresentable {
    let output: Output

    func makeNSView(context _: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isEditable = false
        view.usesFindBar = true
        view.textContainerInset = NSSize(width: 8, height: 8)
        view.layoutManager?.replaceTextStorage(output.text)
        view.setAccessibilityLabel("Output")
        output.view = view
        DispatchQueue.main.async { view.scrollToEndOfDocument(nil) }
        return scroll
    }

    func updateNSView(_: NSScrollView, context _: Context) {}
}
