import SwiftUI

/// 全局任务状态：负责从云端拉取、本地操作后写回
@MainActor
final class TodoStore: ObservableObject {
    @Published var items: [TodoItem] = []
    @Published var isLoading = false
    @Published var lastError: String? = nil

    /// 从云端刷新
    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await CloudService.shared.fetchAll()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// 新增
    func add(_ item: TodoItem) async {
        items.append(item)
        do { try await CloudService.shared.upsert(item); lastError = nil }
        catch { lastError = error.localizedDescription }
        await refresh()
    }

    /// 勾选 / 取消勾选
    func toggle(_ item: TodoItem) async {
        guard let idx = items.firstIndex(where: { $0.task_key == item.task_key }) else { return }
        items[idx].done.toggle()
        if items[idx].done {
            items[idx].done_time = TodoItem.nowString()
            if items[idx].isPeriodic {
                items[idx].done_count = (items[idx].done_count ?? 0) + 1
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "zh_CN")
                items[idx].last_done = f.string(from: Date())
            }
        } else {
            items[idx].done_time = nil
        }
        let updated = items[idx]
        do { try await CloudService.shared.upsert(updated); lastError = nil }
        catch { lastError = error.localizedDescription }
    }

    /// 删除（软删除，两端对称）
    func remove(_ item: TodoItem) async {
        items.removeAll { $0.task_key == item.task_key }
        do { try await CloudService.shared.softDelete(item.task_key); lastError = nil }
        catch { lastError = error.localizedDescription }
    }

    /// 三模块分组（排序规则与电脑端一致）
    func todos() -> [TodoItem] {
        items.filter { $0.category == .todo }
            .sorted { sortByDue($0, $1) }
    }
    func periodics() -> [TodoItem] {
        items.filter { $0.category == .periodic }
            .sorted { sortByDue($0, $1) }
    }
    func dones() -> [TodoItem] {
        items.filter { $0.category == .done }
            .sorted { ($0.done_time ?? $0.created ?? "") > ($1.done_time ?? $1.created ?? "") }
    }

    private func sortByDue(_ a: TodoItem, _ b: TodoItem) -> Bool {
        switch (a.due, b.due) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return (a.created ?? "") < (b.created ?? "")
        }
    }
}
