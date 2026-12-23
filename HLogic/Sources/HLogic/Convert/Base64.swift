//
//  Base64.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - Base64 编解码

/// Base64 编解码工具：标准模式 + URL 安全模式（RFC 4648 §5）
public enum Base64 {
    /// 标准 Base64 编码（含 = 填充）
    public static func encode(_ string: String) -> String {
        Data(string.utf8).base64EncodedString()
    }

    /// 移除空白/换行后按标准 Base64 解码为字节；非法输入返回 nil
    public static func decodeData(_ string: String) -> Data? {
        let compact = string.filter { !$0.isWhitespace }
        return Data(base64Encoded: compact)
    }

    /// 标准 Base64 解码为字符串；非法输入或非 UTF-8 字节返回 nil
    public static func decode(_ string: String) -> String? {
        guard let data = decodeData(string) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// URL 安全 Base64 编码：+ → -，/ → _，去掉 = 填充
    public static func encodeURLSafe(_ string: String) -> String {
        Data(string.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// URL 安全 Base64 解码为字节：兼容 - _ 与无填充输入；非法输入返回 nil
    public static func decodeURLSafeData(_ string: String) -> Data? {
        var normalized = string
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        // 补齐 '=' 填充（按 UTF-8 字节数对 4 取余）
        let remainder = normalized.utf8.count % 4
        if remainder == 1 { return nil }
        if remainder != 0 {
            normalized += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: normalized)
    }

    /// URL 安全 Base64 解码为字符串；非法输入或非 UTF-8 字节返回 nil
    public static func decodeURLSafe(_ string: String) -> String? {
        guard let data = decodeURLSafeData(string) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
