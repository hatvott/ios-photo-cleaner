import SwiftUI
import Charts
import PhotoCleanerCore

/// Lịch sử dọn dẹp: tổng đã giải phóng, biểu đồ 30 ngày gần nhất và danh sách theo ngày.
struct HistoryView: View {
    @EnvironmentObject private var model: AppViewModel
    private let chartDays = 30

    var body: some View {
        Group {
            if model.history.records.isEmpty {
                emptyState
            } else {
                content
            }
        }
        .navigationTitle(Text("Cleanup history"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Mascot(size: 72)
            Text("No cleanups yet")
                .font(.headline)
            Text("Photos and videos you delete with this app will show up here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }

    private var content: some View {
        let days = model.history.days(calendar: .current)
        return List {
            Section {
                total
            } footer: {
                Text("Deleted items stay in Recently Deleted for 30 days. The space is freed once it is emptied.")
            }
            Section {
                chart(days)
            } header: {
                Text("Last 30 days")
            }
            Section {
                ForEach(days) { day in
                    LabeledContent {
                        Text(Fmt.size(day.freedBytes, estimated: day.isEstimated))
                    } label: {
                        Text(Fmt.date(day.day))
                        Text("\(day.itemCount) items")
                    }
                }
            } header: {
                Text("By day")
            }
        }
    }

    private var total: some View {
        let history = model.history
        let size = Fmt.bytes(history.totalBytes)
        let freed = history.isEstimated ? Text("Freed about \(size)") : Text("Freed \(size)")
        return (freed + Text(verbatim: " · ") + Text("\(history.totalItems) items"))
            .font(.title3.bold())
            .accessibilityIdentifier("history.total")
    }

    private func chart(_ days: [CleanupDay]) -> some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: 1 - chartDays, to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return Chart(days.filter { $0.day >= start && $0.day < end }) { day in
            BarMark(
                x: .value("Day", day.day, unit: .day),
                y: .value("Freed", Double(day.freedBytes))
            )
            .foregroundStyle(Theme.primary)
        }
        .chartXScale(domain: start...end)
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let bytes = value.as(Double.self) {
                        Text(Fmt.bytes(Int64(bytes)))
                    }
                }
            }
        }
        .frame(height: 180)
        .padding(.vertical, 8)
    }
}
