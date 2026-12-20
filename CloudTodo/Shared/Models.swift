import Foundation

/// 任务模型：字段与云端 todos 表 / 桌面端 / PWA 完全一致
struct TodoItem: Codable, Identifiable, Equatable {
    var task_key: String = ""
    var text: String = ""
    var done: Bool = false
    var created: String? = nil
    var due: String? = nil
    var note: String? = nil
    var done_time: String? = nil
    var repeat_kind: String? = nil
    var custom_days: Int? = nil
    var last_done: String? = nil
    var done_count: Int? = 0
    var month_day: Int? = nil
    var deleted: Bool = false
    var updated_at: String? = nil
    var owner_id: String? = nil

    var id: String { task_key }

    /// 是否定期任务
    var isPeriodic: Bool {
        guard let r = repeat_kind else { return false }
        return !r.isEmpty
    }

    /// 分类：todo=日常待办 / periodic=定期待办 / done=已完事项（与电脑版、PWA 规则一致）
    var category: TodoCategory {
        if isPeriodic && !done { return .periodic }
        if done { return .done }
        return .todo
    }

    enum CodingKeys: String, CodingKey {
        case task_key, text, done, created, due, note, done_time,
             repeat_kind, custom_days, last_done, done_count, month_day,
             deleted, updated_at, owner_id
    }

    /// 解码时容忍云端缺失字段
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        task_key = try c.decodeIfPresent(String.self, forKey: .task_key) ?? ""
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        created = try c.decodeIfPresent(String.self, forKey: .created)
        due = try c.decodeIfPresent(String.self, forKey: .due)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        done_time = try c.decodeIfPresent(String.self, forKey: .done_time)
        repeat_kind = try c.decodeIfPresent(String.self, forKey: .repeat_kind)
        custom_days = try c.decodeIfPresent(Int.self, forKey: .custom_days)
        last_done = try c.decodeIfPresent(String.self, forKey: .last_done)
        done_count = try c.decodeIfPresent(Int.self, forKey: .done_count) ?? 0
        month_day = try c.decodeIfPresent(Int.self, forKey: .month_day)
        deleted = try c.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
        updated_at = try c.decodeIfPresent(String.self, forKey: .updated_at)
        owner_id = try c.decodeIfPresent(String.self, forKey: .owner_id)
    }

    init() {}

    /// 本地新建一条任务
    static func new(text: String, due: String? = nil, note: String? = nil,
                    repeatKind: String? = nil, customDays: Int? = nil, monthDay: Int? = nil) -> TodoItem {
        var t = TodoItem()
        t.task_key = "k_" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        t.text = text
        t.due = due
        t.note = note
        t.repeat_kind = repeatKind
        t.custom_days = customDays
        t.month_day = monthDay
        t.created = Self.nowString()
        t.done_count = 0
        t.deleted = false
        return t
    }

    static func nowString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "zh_CN")
        return f.string(from: Date())
    }
}

enum TodoCategory: String, CaseIterable {
    case todo = "日常待办"
    case periodic = "定期待办"
    case done = "已完事项"
}

/// 三模块分类统计（供 Widget 使用）
struct TodoCounts {
    var todo: Int = 0
    var periodic: Int = 0
    var done: Int = 0

    init() {}

    init(items: [TodoItem]) {
        let live = items.filter { !$0.deleted }
        todo = live.filter { $0.category == .todo }.count
        periodic = live.filter { $0.category == .periodic }.count
        done = live.filter { $0.category == .done }.count
    }

    init(todo: Int, periodic: Int, done: Int) {
        self.todo = todo
        self.periodic = periodic
        self.done = done
    }
}

/// 周期名称
func repeatLabel(_ t: TodoItem) -> String {
    switch t.repeat_kind ?? "" {
    case "daily": return "每天"
    case "weekly": return "每周"
    case "monthly": return "每月"
    case "custom":
        if let d = t.custom_days { return "每\(d)天" }
        return "自定义"
    case "month_day":
        if let d = t.month_day { return "每月\(d)日" }
        return "每月"
    default: return ""
    }
}
