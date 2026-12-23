//
//  URLCodec.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - URL 编码/解码

/// URL 百分号编码工具
public enum URLCodec {
    /// 整体 URL 编码时保留的字符：字母数字 + unreserved（-._~）+ 结构字符（RFC 3986 reserved）
    private static let urlStructural: CharacterSet = {
        var set = CharacterSet()
        set.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        set.insert(charactersIn: "-._~:/?#[]@!$&'()*+,;=")
        return set
    }()

    /// 编码整段字符串：保留 URL 结构字符（/ : ? = & # 等）与字母数字，只编码不安全字符
    public static func encode(_ string: String) -> String {
        string.addingPercentEncoding(withAllowedCharacters: urlStructural) ?? string
    }

    /// 解码百分号编码；非法序列返回 nil
    public static func decode(_ string: String) -> String? {
        string.removingPercentEncoding
    }

    private static let hexDigits: [UInt8] = Array("0123456789ABCDEF".utf8)

    /// 查询参数模式编码（application/x-www-form-urlencoded）：空格 → +，字面 + 与 % → %XX
    public static func encodeQuery(_ string: String) -> String {
        var output: [UInt8] = []
        output.reserveCapacity(string.utf8.count)
        let percent = UInt8(ascii: "%")
        for byte in string.utf8 {
            switch byte {
            case 0x20: // 空格 → +
                output.append(UInt8(ascii: "+"))
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2D, 0x2E, 0x5F, 0x7E:
                output.append(byte)
            default:
                output.append(percent)
                output.append(hexDigits[Int(byte >> 4)])
                output.append(hexDigits[Int(byte & 0x0F)])
            }
        }
        return String(decoding: output, as: UTF8.self)
    }

    /// 查询参数模式解码：+ → 空格，再按百分号解码；非法序列返回 nil
    public static func decodeQuery(_ string: String) -> String? {
        let withSpaces = string.replacingOccurrences(of: "+", with: " ")
        return withSpaces.removingPercentEncoding
    }
}
