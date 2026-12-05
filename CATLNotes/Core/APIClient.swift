import Foundation

enum APIError: LocalizedError {
    case transport(String)
    case server(String)
    case decode

    var errorDescription: String? {
        switch self {
        case .transport(let message):
            return message
        case .server(let message):
            return message
        case .decode:
            return "服务器返回的数据无法识别"
        }
    }
}

struct APIClient: Sendable {
    var baseURL: URL

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    func bootstrap(date: String?) async throws -> BootstrapPayload {
        var query: [String: String] = [:]
        if let date, !date.isEmpty {
            query["date"] = date
        }
        let page: BootstrapPayload = try await get("/api/bootstrap", query: query)
        guard page.ok else { throw APIError.server("初始化失败") }
        return page
    }

    func health() async throws -> HealthInfo {
        let status: HealthInfo = try await get("/api/health")
        guard status.ok else { throw APIError.server("服务器没有就绪") }
        return status
    }

    func createRecord(location: String, item: String, reason: String, qty: Int) async throws {
        try await submit(
            "/api/records",
            body: RecordBody(line: location, item: item, faultReason: reason, qty: qty),
            fallback: "保存失败"
        )
    }

    func updateRecord(id: Int, location: String, item: String, reason: String, qty: Int) async throws {
        try await submit(
            "/api/records/\(id)/update",
            body: RecordBody(line: location, item: item, faultReason: reason, qty: qty),
            fallback: "修改失败"
        )
    }

    func deleteRecord(id: Int) async throws {
        try await submit("/api/records/\(id)/delete", body: EmptyBody(), fallback: "删除失败")
    }

    func summarize(date: String) async throws {
        try await submit("/api/summary", body: DateBody(date: date), fallback: "汇总失败")
    }

    func addItem(name: String) async throws -> ItemEnvelope {
        let body = try JSONEncoder().encode(NameBody(name: name))
        let envelope: ItemEnvelope = try await post("/api/items", body: body)
        guard envelope.ok, !envelope.name.isEmpty else {
            throw APIError.server(envelope.error ?? "没加上")
        }
        return envelope
    }

    func stats(date: String) async throws -> DayStats {
        let page: StatsPage = try await get("/api/stats", query: ["date": date])
        guard page.ok else { throw APIError.server("统计失败") }
        return page.stats
    }

    func markdown(date: String) async throws -> String {
        guard date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else {
            throw APIError.server("日期格式不正确")
        }
        var request = try make("/api/daily/\(date).md", method: "GET")
        request.setValue("text/markdown, text/plain, */*", forHTTPHeaderField: "Accept")
        let (data, http) = try await perform(request)
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.server("归档还没生成（\(http.statusCode)）")
        }
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            throw APIError.decode
        }
        return text
    }

    func rangeExport(from start: String, to end: String) async throws -> String {
        let pattern = #"^\d{4}-\d{2}-\d{2}$"#
        guard start.range(of: pattern, options: .regularExpression) != nil,
              end.range(of: pattern, options: .regularExpression) != nil
        else { throw APIError.server("日期格式不正确") }
        var request = try make("/api/export.md", method: "GET", query: ["from": start, "to": end])
        request.setValue("text/markdown, text/plain, */*", forHTTPHeaderField: "Accept")
        let (data, http) = try await perform(request)
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.server("导出失败（\(http.statusCode)）")
        }
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
            throw APIError.decode
        }
        return text
    }

    private func submit<Body: Encodable>(_ path: String, body: Body, fallback: String) async throws {
        let payload = try JSONEncoder().encode(body)
        let envelope: OKEnvelope = try await post(path, body: payload)
        guard envelope.ok else {
            throw APIError.server(envelope.error ?? envelope.message ?? fallback)
        }
    }

    private func get<Response: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> Response {
        let request = try make(path, method: "GET", query: query)
        return try await send(request)
    }

    private func post<Response: Decodable>(_ path: String, body: Data) async throws -> Response {
        let request = try make(path, method: "POST", body: body)
        return try await send(request)
    }

    private func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, http) = try await perform(request)
        if !(200..<300).contains(http.statusCode) {
            if let envelope = try? JSONDecoder().decode(OKEnvelope.self, from: data),
               let message = envelope.error, !message.isEmpty {
                throw APIError.server(message)
            }
            throw APIError.server("请求失败（\(http.statusCode)）")
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw APIError.decode
        }
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await Self.session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.server("没有收到 HTTP 响应")
            }
            return (data, http)
        } catch let error as APIError {
            throw error
        } catch let error as URLError {
            throw APIError.transport(Self.transportMessage(error))
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    private func make(
        _ path: String,
        method: String,
        query: [String: String] = [:],
        body: Data? = nil
    ) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.server("地址无效")
        }
        components.path = path
        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { throw APIError.server("地址无效") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("CATLNotes-iOS/1.0", forHTTPHeaderField: "User-Agent")
        if let body {
            request.httpBody = body
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private static func transportMessage(_ error: URLError) -> String {
        if error.code == .timedOut {
            return "连接超时。请确认当前网络能访问所选地址。"
        }
        if error.code == .cannotConnectToHost
            || error.code == .cannotFindHost
            || error.code == .networkConnectionLost
            || error.code == .notConnectedToInternet
            || error.code == .dataNotAllowed {
            return "连不上服务器。宿舍和公司要切换对应地址。"
        }
        return "网络错误：\(error.localizedDescription)"
    }
}

private struct StatsPage: Decodable {
    var ok: Bool
    var stats: DayStats
}

private struct OKEnvelope: Decodable {
    var ok: Bool
    var message: String?
    var error: String?
}

struct ItemEnvelope: Decodable, Sendable {
    var ok: Bool
    var name: String
    var items: [String]
    var error: String?
}

private struct RecordBody: Encodable {
    var line: String
    var item: String
    var faultReason: String
    var qty: Int

    enum CodingKeys: String, CodingKey {
        case line, item, qty
        case faultReason = "fault_reason"
    }
}

private struct DateBody: Encodable {
    var date: String
}

private struct NameBody: Encodable {
    var name: String
}

private struct EmptyBody: Encodable {}
