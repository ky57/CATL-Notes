import Foundation

enum ServerEndpoint: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dorm
    case company
    case custom

    static let dormHostDefault = "192.168.1.12"
    static let companyHostDefault = "100.72.205.13"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dorm:
            return "宿舍"
        case .company:
            return "公司"
        case .custom:
            return "add IP"
        }
    }

    static let portText: String = {
        let bundled = Bundle.main.object(forInfoDictionaryKey: "CATLServerPort") as? String
        if let bundled, bundled == "9527" {
            return bundled
        }
        return "9527"
    }()

    var port: Int {
        Int(Self.portText) ?? 9527
    }

    func resolvedHost(dorm: String, company: String, custom: String) -> String {
        switch self {
        case .dorm:
            return dorm.trimmingCharacters(in: .whitespacesAndNewlines)
        case .company:
            return company.trimmingCharacters(in: .whitespacesAndNewlines)
        case .custom:
            return custom.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    func baseURL(dorm: String, company: String, custom: String) -> URL? {
        let resolved = resolvedHost(dorm: dorm, company: company, custom: custom)
        guard Self.isValidIPv4(resolved) else { return nil }
        return URL(string: "http://\(resolved):\(Self.portText)")
    }

    static func isValidIPv4(_ raw: String) -> Bool {
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        for part in parts {
            guard (1...3).contains(part.count),
                  part.allSatisfy(\.isNumber),
                  let value = Int(part),
                  (0...255).contains(value) else {
                return false
            }
        }
        return true
    }
}
