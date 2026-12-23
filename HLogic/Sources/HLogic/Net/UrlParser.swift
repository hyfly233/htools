//
//  UrlParser.swift
//  HLogic
//
//  Created by fly hy on 8/8/26.
//

import Foundation

// MARK: - URL 解析器

/// URL 拆解：scheme / host / port / path / query / fragment / 认证信息
public enum UrlParser {
    /// 单条查询参数（保留重复 key 的顺序）
    public struct QueryItem: Equatable, Sendable {
        public let name: String
        public let value: String

        public init(name: String, value: String) {
            self.name = name
            self.value = value
        }
    }

    /// 解析结果
    public struct ParsedURL: Sendable {
        /// 协议（如 https）
        public let scheme: String
        /// 主机名
        public let host: String
        /// 端口（未显式指定时按 scheme 默认值）
        public let port: Int?
        /// 路径（原始百分号编码，可能为空串）
        public let path: String
        /// 查询字符串（不含 ?，保留原始百分号编码，可能为 nil）
        public let query: String?
        /// 片段（不含 #，可能为 nil）
        public let fragment: String?
        /// 用户名（basic auth，可能为 nil）
        public let username: String?
        /// 密码（basic auth，可能为 nil）
        public let password: String?
        /// 查询参数键值对（URL 解码后；重复 key 只保留最后一个）
        public let queryParameters: [String: String]
        /// 查询参数有序列表（保留重复 key）
        public let queryItems: [QueryItem]

        public init(
            scheme: String,
            host: String,
            port: Int?,
            path: String,
            query: String?,
            fragment: String?,
            username: String?,
            password: String?,
            queryParameters: [String: String],
            queryItems: [QueryItem] = []
        ) {
            self.scheme = scheme
            self.host = host
            self.port = port
            self.path = path
            self.query = query
            self.fragment = fragment
            self.username = username
            self.password = password
            self.queryParameters = queryParameters
            self.queryItems = queryItems
        }
    }

    /// 解析错误
    public enum ParseError: LocalizedError, Sendable {
        case invalidURL

        public var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "无法解析的 URL"
            }
        }
    }

    /// 解析 URL；非法输入抛 ParseError
    public static func parse(_ urlString: String) throws -> ParsedURL {
        guard let url = URL(string: urlString),
              let scheme = url.scheme,
              let host = url.host else {
            throw ParseError.invalidURL
        }

        // 端口：显式或按 scheme 默认
        let explicitPort = url.port
        let defaultPort: Int? = {
            switch scheme.lowercased() {
            case "http": 80
            case "https": 443
            case "ftp": 21
            case "ssh": 22
            default: nil
            }
        }()
        let port = explicitPort ?? defaultPort

        // 使用原始百分号编码的 query 作为拆分源，每个字段只解码一次；
        // URLComponents 不可用时直接从原始 URL 字符串截取，绝不回退到已解码的 url.query
        let rawQuery: String?
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            rawQuery = components.percentEncodedQuery
        } else if let questionIndex = urlString.firstIndex(of: "?") {
            let afterQuestion = urlString[urlString.index(after: questionIndex)...]
            let end = afterQuestion.firstIndex(of: "#") ?? afterQuestion.endIndex
            rawQuery = String(afterQuestion[..<end])
        } else {
            rawQuery = nil
        }
        var parameters: [String: String] = [:]
        var items: [QueryItem] = []
        if let query = rawQuery {
            for pair in query.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let rawKey = String(parts[0])
                let rawValue = parts.count > 1 ? String(parts[1]) : ""
                let key = URLCodec.decodeQuery(rawKey) ?? rawKey
                let value = URLCodec.decodeQuery(rawValue) ?? rawValue
                parameters[key] = value
                items.append(QueryItem(name: key, value: value))
            }
        }

        return ParsedURL(
            scheme: scheme,
            host: host,
            port: port,
            path: url.path(percentEncoded: true),
            query: rawQuery,
            fragment: url.fragment,
            username: url.user,
            password: url.password,
            queryParameters: parameters,
            queryItems: items
        )
    }
}
