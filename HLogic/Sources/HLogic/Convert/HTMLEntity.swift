//
//  HTMLEntity.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - HTML 实体编解码

/// HTML 实体编解码：常用命名实体 + 数字实体（十进制/十六进制）
public enum HTMLEntity {
    /// 编码选项：是否转义引号
    public enum EncodeOptions {
        /// 同时转义单双引号（&quot; / &apos;）
        case escapeQuotes
        /// 不转义引号
        case noQuotes
    }

    /// 常用命名实体映射表（~30 条核心，覆盖绝大多数场景）
    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "nbsp": "\u{00A0}", "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}",
        "euro": "\u{20AC}", "pound": "\u{00A3}", "yen": "\u{00A5}", "cent": "\u{00A2}",
        "sect": "\u{00A7}", "para": "\u{00B6}", "middot": "\u{00B7}", "bull": "\u{2022}",
        "hellip": "\u{2026}", "dagger": "\u{2020}", "Dagger": "\u{2021}",
        "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}",
        "ndash": "\u{2013}", "mdash": "\u{2014}", "times": "\u{00D7}", "divide": "\u{00F7}",
        "plusmn": "\u{00B1}", "micro": "\u{00B5}", "deg": "\u{00B0}", "frac12": "\u{00BD}",
    ]

    /// 解码：替换命名实体与数字实体；未知实体原样保留
    public static func decode(_ input: String) -> String {
        guard input.contains("&") else { return input }

        var result = ""
        var index = input.startIndex

        while index < input.endIndex {
            guard let ampIndex = input[index...].firstIndex(of: "&") else {
                result += input[index...]
                break
            }
            result += input[index..<ampIndex]

            let bodyStart = input.index(after: ampIndex)
            // 只在 & 后的 32 个字符窗口内找分号，避免长文本扫描退化
            let searchLimit = input.index(bodyStart, offsetBy: 32, limitedBy: input.endIndex) ?? input.endIndex
            if let semiIndex = input[bodyStart..<searchLimit].firstIndex(of: ";") {
                let body = String(input[bodyStart..<semiIndex])
                if let decoded = decodeEntity(body) {
                    result += decoded
                    index = input.index(after: semiIndex)
                    continue
                }
            }
            // 未知实体或窗口内没有分号：原样保留 & 并继续扫描后续内容
            result.append("&")
            index = bodyStart
        }
        return result
    }

    /// HTML5 Windows-1252 兼容映射（0x80...0x9F 范围）
    private static let c1Replacements: [UInt32: String] = [
        0x80: "€", 0x82: "‚", 0x83: "ƒ", 0x84: "„", 0x85: "…", 0x86: "†", 0x87: "‡",
        0x88: "ˆ", 0x89: "‰", 0x8A: "Š", 0x8B: "‹", 0x8C: "Œ", 0x8E: "Ž",
        0x91: "‘", 0x92: "’", 0x93: "“", 0x94: "”", 0x95: "•", 0x96: "–", 0x97: "—",
        0x98: "˜", 0x99: "™", 0x9A: "š", 0x9B: "›", 0x9C: "œ", 0x9E: "ž", 0x9F: "Ÿ",
    ]

    /// 解码单个实体体（不含 & 与 ;）
    private static func decodeEntity(_ body: String) -> String? {
        if body.hasPrefix("#x") || body.hasPrefix("#X") {
            return decodeNumeric(String(body.dropFirst(2)), radix: 16)
        }
        if body.hasPrefix("#") {
            return decodeNumeric(String(body.dropFirst()), radix: 10)
        }
        return namedEntities[body]
    }

    /// 解析数字字符引用并过滤非法 Unicode scalar（非法值按 HTML5 替换为 U+FFFD）
    private static func decodeNumeric(_ digits: String, radix: Int) -> String? {
        guard !digits.isEmpty else { return nil }
        let valid: Bool
        switch radix {
        case 16:
            valid = digits.utf8.allSatisfy {
                ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x46) || ($0 >= 0x61 && $0 <= 0x66)
            }
        default:
            valid = digits.utf8.allSatisfy { $0 >= 0x30 && $0 <= 0x39 }
        }
        guard valid else { return nil }
        guard let value = UInt32(digits, radix: radix) else {
            // 数值溢出 UInt32 也按非法数字字符引用替换为 U+FFFD
            return "\u{FFFD}"
        }
        if value == 0 || value > 0x10_FFFF || (0xD800...0xDFFF).contains(value) {
            return "\u{FFFD}"
        }
        if let mapped = c1Replacements[value] {
            return mapped
        }
        guard let scalar = UnicodeScalar(value) else { return "\u{FFFD}" }
        return String(scalar)
    }

    /// 编码：按 Unicode 标量转义，确保 ASCII 特殊字符即使与组合符成簇也不会漏转义
    public static func encode(_ input: String, options: EncodeOptions = .escapeQuotes) -> String {
        var result = ""
        for scalar in input.unicodeScalars {
            switch scalar.value {
            case 0x26: result += "&amp;"
            case 0x3C: result += "&lt;"
            case 0x3E: result += "&gt;"
            case 0x22:
                result += options == .escapeQuotes ? "&quot;" : "\""
            case 0x27:
                result += options == .escapeQuotes ? "&apos;" : "'"
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
