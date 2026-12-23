//
//  JwtDecoder.swift
//  HLogic
//
//  Created by fly hy on 8/5/26.
//

import Foundation

// MARK: - JWT 解码

/// JWT 解码器：header.payload.signature 三段解析（base64url 无填充），仅解码不验签
public enum JwtDecoder {
    /// 单段 base64url 最大字节数
    private static let maxSegmentBytes = 512 * 1024
    /// 编码后 base64url 段长度上限（按最大字节数折算，避免先解码超大输入）
    private static let maxEncodedSegmentLength = (maxSegmentBytes * 4) / 3 + 8
    /// JSON 最大嵌套深度
    private static let maxJSONDepth = 128

    /// 解码结果
    public struct DecodedJWT {
        /// header JSON 字典
        public let header: [String: Any]
        /// payload JSON 字典
        public let payload: [String: Any]
        /// 签名原文（base64url 段，未解码）
        public let signature: String
        /// 算法（header.alg）
        public let algorithm: String?
        /// 过期时间戳（payload.exp，秒）
        public let expirationTimestamp: TimeInterval?
        /// 签发时间戳（payload.iat，秒）
        public let issuedAtTimestamp: TimeInterval?

        public init(
            header: [String: Any],
            payload: [String: Any],
            signature: String,
            algorithm: String?,
            expirationTimestamp: TimeInterval?,
            issuedAtTimestamp: TimeInterval?
        ) {
            self.header = header
            self.payload = payload
            self.signature = signature
            self.algorithm = algorithm
            self.expirationTimestamp = expirationTimestamp
            self.issuedAtTimestamp = issuedAtTimestamp
        }
    }

    /// 错误类型
    public enum DecodeError: LocalizedError {
        case invalidStructure
        case invalidSegment(String)

        public var errorDescription: String? {
            switch self {
            case .invalidStructure:
                return "JWT 格式错误：需为 header.payload.signature 三段"
            case .invalidSegment(let detail):
                return "JWT 段解码失败：\(detail)"
            }
        }
    }

    /// 解码 JWT（不验签）；格式或 JSON 非法抛 DecodeError
    public static func decode(_ jwt: String) throws -> DecodedJWT {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3 else {
            throw DecodeError.invalidStructure
        }
        let labels = ["header", "payload", "signature"]
        for (index, part) in parts.enumerated() {
            guard part.utf8.count <= Self.maxEncodedSegmentLength else {
                throw DecodeError.invalidSegment("\(labels[index]) 过大")
            }
        }
        // 签名段允许空（alg:none 场景），非空时必须是合法 base64url
        if !parts[2].isEmpty, Base64.decodeURLSafeData(parts[2]) == nil {
            throw DecodeError.invalidSegment("signature 不是合法的 base64url")
        }

        let header = try parseSegment(parts[0], label: "header")
        let payload = try parseSegment(parts[1], label: "payload")

        let algorithm = header["alg"] as? String
        let exp = numericValue(payload["exp"])
        let iat = numericValue(payload["iat"])

        return DecodedJWT(
            header: header,
            payload: payload,
            signature: parts[2],
            algorithm: algorithm,
            expirationTimestamp: exp,
            issuedAtTimestamp: iat
        )
    }

    /// 仅把真实 JSON 数字转成 TimeInterval，排除 JSON 布尔（NSNumber 子类）
    private static func numericValue(_ value: Any?) -> TimeInterval? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        return number.doubleValue
    }

    /// 扫描 JSON 字节统计嵌套深度（忽略字符串内括号）
    private static func validateJSONDepth(_ data: Data) -> Bool {
        var depth = 0
        var inString = false
        var escaped = false
        for byte in data {
            if inString {
                if escaped {
                    escaped = false
                } else if byte == 0x5C {
                    escaped = true
                } else if byte == 0x22 {
                    inString = false
                }
                continue
            }
            switch byte {
            case 0x22:
                inString = true
            case 0x7B, 0x5B:
                depth += 1
                if depth > maxJSONDepth { return false }
            case 0x7D, 0x5D:
                depth -= 1
            default:
                break
            }
        }
        return true
    }

    /// 解析单段：base64url 解码 → JSON 字典
    private static func parseSegment(_ segment: String, label: String) throws -> [String: Any] {
        // 复用 Base64 URL 安全解码（- _ 与无填充），直接对字节解析 JSON
        guard let data = Base64.decodeURLSafeData(segment) else {
            throw DecodeError.invalidSegment("\(label) 不是合法的 base64url")
        }
        guard data.count <= maxSegmentBytes else {
            throw DecodeError.invalidSegment("\(label) 解码后过大（最多 \(maxSegmentBytes) 字节）")
        }
        guard validateJSONDepth(data) else {
            throw DecodeError.invalidSegment("\(label) JSON 嵌套过深（最多 \(maxJSONDepth) 层）")
        }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            throw DecodeError.invalidSegment("\(label) 不是合法的 JSON 对象")
        }
        return dict
    }
}
