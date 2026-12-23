//
//  HttpStatus.swift
//  HLogic
//
//  Created by fly hy on 8/8/26.
//

import Foundation

// MARK: - HTTP 状态码速查

/// HTTP 状态码速查：常用状态码枚举（编译期静态数据，零运行时开销）
public enum HttpStatus {
    /// 状态码分类
    public enum Category: String, CaseIterable, Sendable {
        case informational = "1xx 信息"
        case success = "2xx 成功"
        case redirection = "3xx 重定向"
        case clientError = "4xx 客户端错误"
        case serverError = "5xx 服务端错误"
    }

    /// 单条状态码条目
    public struct Entry: Sendable {
        /// 状态码
        public let code: Int
        /// 英文短语
        public let phrase: String
        /// 中文描述
        public let chinese: String

        /// 状态码分类
        public var category: Category? {
            HttpStatus.category(for: code)
        }

        public init(code: Int, phrase: String, chinese: String) {
            self.code = code
            self.phrase = phrase
            self.chinese = chinese
        }
    }

    /// 状态码索引（O(1) 查找）
    private static let index: [Int: Entry] = Dictionary(
        allEntries.map { ($0.code, $0) },
        uniquingKeysWith: { _, latest in latest }
    )

    /// 查找状态码；未知抛错误
    public static func lookup(code: Int) throws -> Entry {
        guard let entry = index[code] else {
            throw LookupError.unknownCode(code)
        }
        return entry
    }

    /// 查找错误
    public enum LookupError: LocalizedError, Sendable {
        case unknownCode(Int)

        public var errorDescription: String? {
            switch self {
            case .unknownCode(let code):
                return "未收录状态码：\(code)"
            }
        }
    }

    /// 状态码分类
    public static func category(for code: Int) -> Category? {
        switch code {
        case 100...199: .informational
        case 200...299: .success
        case 300...399: .redirection
        case 400...499: .clientError
        case 500...599: .serverError
        default: nil
        }
    }

    /// 全部条目（常用状态码）
    public static let allEntries: [Entry] = [
        // 1xx
        Entry(code: 100, phrase: "Continue", chinese: "继续"),
        Entry(code: 101, phrase: "Switching Protocols", chinese: "切换协议"),
        Entry(code: 102, phrase: "Processing", chinese: "处理中"),
        Entry(code: 103, phrase: "Early Hints", chinese: "早期提示"),
        // 2xx
        Entry(code: 200, phrase: "OK", chinese: "请求成功"),
        Entry(code: 201, phrase: "Created", chinese: "已创建"),
        Entry(code: 202, phrase: "Accepted", chinese: "已接受"),
        Entry(code: 203, phrase: "Non-Authoritative Information", chinese: "非权威信息"),
        Entry(code: 204, phrase: "No Content", chinese: "无内容"),
        Entry(code: 205, phrase: "Reset Content", chinese: "重置内容"),
        Entry(code: 206, phrase: "Partial Content", chinese: "部分内容"),
        Entry(code: 207, phrase: "Multi-Status", chinese: "多状态"),
        Entry(code: 208, phrase: "Already Reported", chinese: "已上报"),
        Entry(code: 226, phrase: "IM Used", chinese: "已使用实例操作"),
        // 3xx
        Entry(code: 300, phrase: "Multiple Choices", chinese: "多种选择"),
        Entry(code: 301, phrase: "Moved Permanently", chinese: "永久移动"),
        Entry(code: 302, phrase: "Found", chinese: "临时移动"),
        Entry(code: 303, phrase: "See Other", chinese: "查看其他位置"),
        Entry(code: 304, phrase: "Not Modified", chinese: "未修改"),
        Entry(code: 305, phrase: "Use Proxy", chinese: "使用代理"),
        Entry(code: 307, phrase: "Temporary Redirect", chinese: "临时重定向"),
        Entry(code: 308, phrase: "Permanent Redirect", chinese: "永久重定向"),
        // 4xx
        Entry(code: 400, phrase: "Bad Request", chinese: "请求错误"),
        Entry(code: 401, phrase: "Unauthorized", chinese: "未认证"),
        Entry(code: 402, phrase: "Payment Required", chinese: "需要付款"),
        Entry(code: 403, phrase: "Forbidden", chinese: "禁止访问"),
        Entry(code: 404, phrase: "Not Found", chinese: "资源不存在"),
        Entry(code: 405, phrase: "Method Not Allowed", chinese: "方法不允许"),
        Entry(code: 406, phrase: "Not Acceptable", chinese: "无法接受"),
        Entry(code: 407, phrase: "Proxy Authentication Required", chinese: "需要代理认证"),
        Entry(code: 408, phrase: "Request Timeout", chinese: "请求超时"),
        Entry(code: 409, phrase: "Conflict", chinese: "冲突"),
        Entry(code: 410, phrase: "Gone", chinese: "资源已删除"),
        Entry(code: 411, phrase: "Length Required", chinese: "需要内容长度"),
        Entry(code: 412, phrase: "Precondition Failed", chinese: "前置条件失败"),
        Entry(code: 413, phrase: "Payload Too Large", chinese: "负载过大"),
        Entry(code: 414, phrase: "URI Too Long", chinese: "URI 过长"),
        Entry(code: 415, phrase: "Unsupported Media Type", chinese: "不支持的媒体类型"),
        Entry(code: 416, phrase: "Range Not Satisfiable", chinese: "范围无法满足"),
        Entry(code: 417, phrase: "Expectation Failed", chinese: "期望失败"),
        Entry(code: 418, phrase: "I'm a Teapot", chinese: "我是茶壶（彩蛋）"),
        Entry(code: 421, phrase: "Misdirected Request", chinese: "错误定向请求"),
        Entry(code: 422, phrase: "Unprocessable Entity", chinese: "无法处理的实体"),
        Entry(code: 423, phrase: "Locked", chinese: "已锁定"),
        Entry(code: 424, phrase: "Failed Dependency", chinese: "依赖失败"),
        Entry(code: 425, phrase: "Too Early", chinese: "请求过早"),
        Entry(code: 426, phrase: "Upgrade Required", chinese: "需要升级"),
        Entry(code: 428, phrase: "Precondition Required", chinese: "需要前置条件"),
        Entry(code: 429, phrase: "Too Many Requests", chinese: "请求过多"),
        Entry(code: 431, phrase: "Request Header Fields Too Large", chinese: "请求头过大"),
        Entry(code: 451, phrase: "Unavailable For Legal Reasons", chinese: "法律原因不可用"),
        // 5xx
        Entry(code: 500, phrase: "Internal Server Error", chinese: "服务器内部错误"),
        Entry(code: 501, phrase: "Not Implemented", chinese: "未实现"),
        Entry(code: 502, phrase: "Bad Gateway", chinese: "网关错误"),
        Entry(code: 503, phrase: "Service Unavailable", chinese: "服务不可用"),
        Entry(code: 504, phrase: "Gateway Timeout", chinese: "网关超时"),
        Entry(code: 505, phrase: "HTTP Version Not Supported", chinese: "HTTP 版本不支持"),
        Entry(code: 506, phrase: "Variant Also Negotiates", chinese: "变体协商"),
        Entry(code: 507, phrase: "Insufficient Storage", chinese: "存储不足"),
        Entry(code: 508, phrase: "Loop Detected", chinese: "检测到循环"),
        Entry(code: 510, phrase: "Not Extended", chinese: "未扩展"),
        Entry(code: 511, phrase: "Network Authentication Required", chinese: "需要网络认证"),
    ]
}
