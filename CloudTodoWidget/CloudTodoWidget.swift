import WidgetKit
import SwiftUI
import UIKit

/// 云待办主屏小组件：三分类统计（日常 / 定期 / 已完）
/// 独立通过 REST 读取云端数据，不依赖 App Group，因此免费 Apple ID 签名也能显示。

struct CountEntry: TimelineEntry {
    let date: Date
    var counts: TodoCounts
    var failed: Bool = false
}

struct CountProvider: TimelineProvider {
    func placeholder(in context: Context) -> CountEntry {
        CountEntry(date: Date(), counts: TodoCounts())
    }

    func getSnapshot(in context: Context, completion: @escaping (CountEntry) -> Void) {
        completion(CountEntry(date: Date(), counts: TodoCounts()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CountEntry>) -> Void) {
        Task {
            var entry = CountEntry(date: Date(), counts: TodoCounts())
            do {
                let items = try await CloudService.shared.fetchAll()
                entry.counts = TodoCounts(items: items)
            } catch {
                entry.failed = true
            }
            // 每 15 分钟刷新一次（WidgetKit 系统预算内的合理频率）
            let next = Date().addingTimeInterval(15 * 60)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}

struct CloudTodoWidgetEntryView: View {
    var entry: CountProvider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        Group {
            if entry.failed {
                AnyView(ErrorView())
            } else if family == .systemSmall {
                AnyView(SmallView(counts: entry.counts))
            } else {
                AnyView(MediumView(counts: entry.counts))
            }
        }
        .widgetURL(URL(string: "cloudtodo://open"))
    }
}

// MARK: - 小号：三行紧凑
struct SmallView: View {
    let counts: TodoCounts
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "checklist").foregroundColor(.purple)
                Text("云待办").font(.headline)
            }
            StatRow(color: .blue, icon: "circle", label: "日常", value: counts.todo)
            StatRow(color: .purple, icon: "repeat", label: "定期", value: counts.periodic)
            StatRow(color: .green, icon: "checkmark.circle", label: "已完", value: counts.done)
        }
        .padding()
    }
}

// MARK: - 中号：三列卡片
struct MediumView: View {
    let counts: TodoCounts
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "checklist").foregroundColor(.purple)
                Text("云待办 · 概览").font(.headline)
                Spacer()
            }
            HStack(spacing: 12) {
                StatCard(color: .blue, icon: "circle", title: "日常待办", value: counts.todo)
                StatCard(color: .purple, icon: "repeat", title: "定期待办", value: counts.periodic)
                StatCard(color: .green, icon: "checkmark.circle", title: "已完事项", value: counts.done)
            }
        }
        .padding()
    }
}

struct StatRow: View {
    let color: Color
    let icon: String
    let label: String
    let value: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundColor(color).frame(width: 18)
            Text(label).font(.subheadline).foregroundColor(.secondary)
            Spacer()
            Text("\(value)").font(.title3).bold().foregroundColor(color)
        }
    }
}

struct StatCard: View {
    let color: Color
    let icon: String
    let title: String
    let value: Int
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundColor(color).font(.title2)
            Text("\(value)").font(.title).bold().foregroundColor(color)
            Text(title).font(.caption2).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 84)
        .background(color.opacity(0.10))
        .cornerRadius(12)
    }
}

struct ErrorView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "wifi.exclamationmark").font(.title2).foregroundColor(.orange)
            Text("同步失败").font(.subheadline)
            Text("打开 App 刷新后重试").font(.caption2).foregroundColor(.secondary)
        }
    }
}

@main
struct CloudTodoWidget: Widget {
    let kind = "CloudTodoWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CountProvider()) { entry in
            CloudTodoWidgetEntryView(entry: entry)
                .padding()
                .background(Color(uiColor: .secondarySystemBackground))
        }
        .configurationDisplayName("云待办")
        .description("主屏一眼看清日常、定期、已完三类待办数量")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemMedium) {
    CloudTodoWidget()
} timeline: {
    CountEntry(date: Date(), counts: TodoCounts(todo: 3, periodic: 2, done: 8))
}
