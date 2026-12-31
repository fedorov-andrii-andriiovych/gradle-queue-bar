import Charts
import QueueCore
import SwiftUI

/// The load of the last minutes against the two limits. Pointing at it shows the numbers of that moment.
struct LoadChart: View {
    let history: History
    let snapshot: Snapshot
    let live: Bool
    @State private var pointed: Date?

    private var start: Date { snapshot.time.addingTimeInterval(-History.seconds) }

    var body: some View {
        let reading = pointed.flatMap(history.nearest)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                figure("CPU", Style.cpu, reading?.cpu ?? snapshot.load?.cpu)
                figure("Memory", Style.memory, reading?.mem ?? snapshot.load?.mem)
                Spacer()
                Text(reading.map { "\(QueueCore.Text.duration(max(0, snapshot.time.timeIntervalSince($0.time)))) ago" } ?? (live ? "now" : "last known"))
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            chart(reading)
        }
    }

    private typealias Text = SwiftUI.Text

    private func figure(_ name: String, _ color: Color, _ value: Double?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 12, height: 3).offset(y: -4)
            Text(name).foregroundStyle(.secondary)
            Text(value.map(QueueCore.Text.percent) ?? "–").font(.title3.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func chart(_ reading: Reading?) -> some View {
        Chart {
            limit("pause", snapshot.limits.pausePercent)
            limit("start", snapshot.limits.startPercent)
            ForEach(history.stretches) { stretch in
                ForEach(stretch.readings, id: \.time) { line($0.time, $0.cpu, "CPU", stretch) }
                ForEach(stretch.readings, id: \.time) { line($0.time, $0.mem, "Memory", stretch) }
            }
            if let reading {
                RuleMark(x: .value("Time", reading.time)).lineStyle(.init(lineWidth: 1)).foregroundStyle(Style.quiet)
            }
        }
        .chartForegroundStyleScale(["CPU": Style.cpu, "Memory": Style.memory])
        .chartLegend(.hidden)
        .chartXScale(domain: start...snapshot.time)
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisGridLine().foregroundStyle(Style.grid)
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%").foregroundStyle(Style.quiet) }
            }
        }
        .chartXAxis {
            AxisMarks(values: [10, 5, 0].map { snapshot.time.addingTimeInterval(-60 * Double($0)) }) { value in
                AxisValueLabel(anchor: value.index == 0 ? .topLeading : value.index == 2 ? .topTrailing : .top) {
                    Text(["10 min ago", "5 min", "now"][value.index]).foregroundStyle(Style.quiet)
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { area in
                Rectangle().fill(.clear).contentShape(Rectangle()).onContinuousHover { phase in
                    guard case .active(let point) = phase, let plot = proxy.plotFrame else {
                        pointed = nil
                        return
                    }
                    pointed = proxy.value(atX: point.x - area[plot].minX)
                }
            }
        }
        .frame(height: 120)
        .accessibilityLabel("Load of the last 10 minutes")
    }

    private func limit(_ name: String, _ percent: Double) -> some ChartContent {
        RuleMark(y: .value(name, percent))
            .lineStyle(.init(lineWidth: 1, dash: [5, 4]))
            .foregroundStyle(Style.quiet)
            .annotation(position: .top, alignment: .leading, spacing: 1) {
                Text("\(name) \(QueueCore.Text.percent(percent))").font(.caption2).foregroundStyle(Style.quiet)
            }
    }

    private func line(_ time: Date, _ value: Double, _ name: String, _ stretch: History.Stretch) -> some ChartContent {
        LineMark(x: .value("Time", time), y: .value("Percent", value),
                 series: .value("Series", "\(name) \(stretch.id.timeIntervalSince1970)"))
            .foregroundStyle(by: .value("Load", name))
            .lineStyle(.init(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }
}
