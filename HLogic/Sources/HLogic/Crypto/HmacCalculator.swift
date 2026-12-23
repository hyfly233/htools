//
//  HmacCalculator.swift
//  HLogic
//
//  Created by fly hy on 8/5/26.
//

import Foundation
import CryptoKit

// MARK: - HMAC 计算

/// HMAC 消息认证码计算：SHA-256 / SHA-512（CryptoKit）
public enum HmacCalculator {
    /// 哈希算法
    public enum Algorithm: String, CaseIterable, Sendable {
        case sha256 = "SHA-256"
        case sha512 = "SHA-512"
    }

    /// 输出格式
    public enum OutputFormat: String, CaseIterable, Sendable {
        case hex = "Hex"
        case base64 = "Base64"
    }

    /// 错误类型
    public enum HmacError: LocalizedError, Sendable {
        case emptyKey

        public var errorDescription: String? {
            switch self {
            case .emptyKey:
                return "密钥不能为空"
            }
        }
    }

    /// 计算 HMAC；返回指定格式的摘要文本
    public static func hmac(message: String, key: String, algorithm: Algorithm, output: OutputFormat) throws -> String {
        guard !key.isEmpty else { throw HmacError.emptyKey }

        let messageData = Data(message.utf8)
        let keyData = Data(key.utf8)

        let digest: Data
        switch algorithm {
        case .sha256:
            digest = Data(HMAC<SHA256>.authenticationCode(for: messageData, using: SymmetricKey(data: keyData)))
        case .sha512:
            digest = Data(HMAC<SHA512>.authenticationCode(for: messageData, using: SymmetricKey(data: keyData)))
        }

        switch output {
        case .hex:
            return digest.map { String(format: "%02x", $0) }.joined()
        case .base64:
            return digest.base64EncodedString()
        }
    }
}
