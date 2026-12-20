import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: TodoStore
    @State private var tab: TodoCategory = .todo
    @State private var showAdd = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 顶部模块切换
                Picker("模块", selection: $tab) {
                    ForEach(TodoCategory.allCases, id: \.self) { c in
                        Text(c.rawValue).tag(c)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if let err = store.lastError {
                    Text("同步异常：\(err)").font(.caption).foregroundColor(.red)
                        .padding(.horizontal)
                }

                TabContent(tab: tab)
                    .environmentObject(store)

                // 底部添加栏
                Button(action: { showAdd = true }) {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("添加待办")
                        Spacer()
                        Text("日常 / 定期 / 详细")
                            .font(.caption).foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.secondarySystemBackground))
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
                .padding()
            }
            .navigationTitle("云待办")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        Button {
                            Task { await store.refresh() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                    }
                }
            }
            .sheet(isPresented: $showAdd) { AddTaskView().environmentObject(store) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .task {
                await store.refresh()
            }
            .refreshable {
                await store.refresh()
            }
        }
    }
}

/// 三个模块的内容列表
struct TabContent: View {
    let tab: TodoCategory
    @EnvironmentObject var store: TodoStore

    var body: some View {
        Group {
            switch tab {
            case .todo:
                TaskList(items: store.todos(), empty: "日常待办已清空")
            case .periodic:
                TaskList(items: store.periodics(), empty: "暂无定期待办")
            case .done:
                TaskList(items: store.dones(), empty: "还没有已完成事项")
            }
        }
    }
}

struct TaskList: View {
    let items: [TodoItem]
    let empty: String
    @EnvironmentObject var store: TodoStore

    var body: some View {
        Group {
            if items.isEmpty {
                VStack {
                    Spacer()
                    Text(empty).foregroundColor(.secondary)
                    Spacer()
                }
            } else {
                List {
                    ForEach(items) { item in
                        TaskRow(item: item)
                            .environmentObject(store)
                    }
                    .onDelete { indexSet in
                        for i in indexSet {
                            Task { await store.remove(items[i]) }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}

struct TaskRow: View {
    let item: TodoItem
    @EnvironmentObject var store: TodoStore

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                Task { await store.toggle(item) }
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(item.done ? .green : .blue)
                    .font(.title3)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.text)
                    .strikethrough(item.done)
                    .foregroundColor(item.done ? .secondary : .primary)
                HStack(spacing: 8) {
                    if item.isPeriodic {
                        Label(repeatLabel(item), systemImage: "repeat")
                            .font(.caption2).foregroundColor(.purple)
                    }
                    if let due = item.due, !due.isEmpty {
                        Label(due, systemImage: "calendar")
                            .font(.caption2).foregroundColor(.orange)
                    }
                    if let n = item.note, !n.isEmpty {
                        Text(n).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                    }
                }
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }
}

struct AddTaskView: View {
    @EnvironmentObject var store: TodoStore
    @Environment(\.dismiss) var dismiss
    @State private var text = ""
    @State private var isPeriodic = false
    @State private var periodType = 0 // 0每天 1每周 2每月 3自定义天数 4每月N日
    @State private var customDays = "7"
    @State private var monthDay = "1"
    @State private var dueDate = Date()
    @State private var hasDue = false
    @State private var note = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("事项内容") {
                    TextField("要做什么？", text: $text)
                    TextField("备注（可选）", text: $note)
                }
                Section("类型") {
                    Toggle("设为定期待办", isOn: $isPeriodic)
                    if isPeriodic {
                        Picker("周期", selection: $periodType) {
                            Text("每天").tag(0)
                            Text("每周").tag(1)
                            Text("每月").tag(2)
                            Text("每 N 天").tag(3)
                            Text("每月 N 日").tag(4)
                        }
                        if periodType == 3 {
                            TextField("间隔天数", text: $customDays).keyboardType(.numberPad)
                        }
                        if periodType == 4 {
                            TextField("每月第几天", text: $monthDay).keyboardType(.numberPad)
                        }
                    } else {
                        Toggle("设置截止日期", isOn: $hasDue)
                        if hasDue { DatePicker("截止日期", selection: $dueDate, displayedComponents: .date) }
                    }
                }
            }
            .navigationTitle("添加待办")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { dismiss(); return }
                        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "zh_CN")
                        let item = TodoItem.new(
                            text: trimmed,
                            due: (!isPeriodic && hasDue) ? f.string(from: dueDate) : nil,
                            note: note.isEmpty ? nil : note,
                            repeatKind: isPeriodic ? ["daily","weekly","monthly","custom","month_day"][periodType] : nil,
                            customDays: (isPeriodic && periodType == 3) ? Int(customDays) : nil,
                            monthDay: (isPeriodic && periodType == 4) ? Int(monthDay) : nil
                        )
                        Task { await store.add(item); dismiss() }
                    }
                }
            }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("同步说明") {
                    Text("本 App 与电脑版、手机网页版共用同一份云端数据。任何一端新增/勾选/删除，其他端会自动同步。")
                        .font(.footnote)
                }
                Section("小组件") {
                    Text("长按主屏幕空白处 → 左上角「+」→ 选择「云待办」→ 添加小组件，即可在主屏看到三分类数量。")
                        .font(.footnote)
                }
            }
            .navigationTitle("设置")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
