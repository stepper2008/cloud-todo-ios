import Foundation

/// 云端同步服务：直接用 REST 读写云数据库（与电脑端 cloud_sync.py、PWA 完全同一套接口）
/// 关键：小组件独立使用本服务，不需要 App Group，因此免费签名也能显示数据。
final class CloudService {
    static let shared = CloudService()

    // 与电脑端、PWA 完全一致的连接参数（设备通道，永不过期）
    private let endpoint = "https://cloud-todo-39428.app.workbuddy.host"
    private let publishableKey = "wbpk_FichNUkt2p1j55SaSsrcrA_UcjIJ3D6LxmlrBjHzNcuqNBBzH4lpQsA"
    private let owner = "wb:0Uv1f0Hl8WdZA1LpIkPqUamzXGM1"

    private var restBase: String { endpoint + "/.cloud/database/rest/todos" }

    // MARK: - 拉取全部未删除任务
    func fetchAll() async throws -> [TodoItem] {
        var comp = URLComponents(string: restBase)!
        comp.queryItems = [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "deleted", value: "eq.false"),
            URLQueryItem(name: "owner_id", value: "eq." + owner),
        ]
        var req = URLRequest(url: comp.url!, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 12)
        req.httpMethod = "GET"
        req.setValue(publishableKey, forHTTPHeaderField: "x-wb-webapp-access-key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "CloudFetch", code: (resp as? HTTPURLResponse)?.statusCode ?? -1,
                          userInfo: [NSLocalizedDescriptionKey: "拉取失败"])
        }
        let decoder = JSONDecoder()
        return try decoder.decode([TodoItem].self, from: data)
    }

    // MARK: - 新增 / 更新（upsert）
    func upsert(_ item: TodoItem) async throws {
        var body = item
        body.owner_id = owner
        var comp = URLComponents(string: restBase)!
        comp.queryItems = [URLQueryItem(name: "on_conflict", value: "owner_id,task_key")]
        var req = URLRequest(url: comp.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.setValue(publishableKey, forHTTPHeaderField: "x-wb-webapp-access-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        let encoder = JSONEncoder()
        req.httpBody = try encoder.encode([body])
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "CloudUpsert", code: (resp as? HTTPURLResponse)?.statusCode ?? -1,
                          userInfo: [NSLocalizedDescriptionKey: "写入失败"])
        }
    }

    // MARK: - 软删除
    func softDelete(_ key: String) async throws {
        var comp = URLComponents(string: restBase)!
        comp.queryItems = [
            URLQueryItem(name: "task_key", value: "eq." + key),
            URLQueryItem(name: "owner_id", value: "eq." + owner),
        ]
        var req = URLRequest(url: comp.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.httpMethod = "PATCH"
        req.setValue(publishableKey, forHTTPHeaderField: "x-wb-webapp-access-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        let now = ISO8601DateFormatter().string(from: Date())
        req.httpBody = try JSONSerialization.data(withJSONObject: ["deleted": true, "updated_at": now])
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "CloudDelete", code: (resp as? HTTPURLResponse)?.statusCode ?? -1,
                          userInfo: [NSLocalizedDescriptionKey: "删除失败"])
        }
    }

    // MARK: - 勾选完成（同步 done / done_time / done_count / last_done）
    func toggleDone(_ item: TodoItem) async throws {
        var t = item
        t.done = !t.done
        if t.done {
            t.done_time = TodoItem.nowString()
            if t.isPeriodic {
                t.done_count = (t.done_count ?? 0) + 1
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "zh_CN")
                t.last_done = f.string(from: Date())
            }
        } else {
            t.done_time = nil
        }
        try await upsert(t)
    }
}
