//
//  JSONFormatter.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - JSON 格式化

/// JSON 格式化/压缩工具：基于 JSONSerialization，错误带说明
///
/// 基于 JSONSerialization 往返会重排键并可能规范化数字写法/合并重复键：
/// 默认 `format`/`minify` 在检测到会丢失信息时抛出 `.lossyRewrite`；
/// 需要强制格式化请使用 `formatAllowLossy`/`minifyAllowLossy` 并展示返回的 warning。
public enum JSONFormatter {
    /// 格式化错误（带说明）
    public enum FormatError: LocalizedError {
        /// 输入为空
        case emptyInput
        /// JSON 解析失败（附带系统错误）
        case invalidJSON(String)
        /// JSON 序列化失败
        case serializeFailed(String)
        /// 缩进参数非法
        case invalidIndent
        /// 格式化会改写/丢失输入信息
        case lossyRewrite(String)

        public var errorDescription: String? {
            switch self {
            case .emptyInput:
                return "输入为空，无法格式化"
            case .invalidJSON(let detail):
                return "JSON 解析失败：\(detail)"
            case .serializeFailed(let detail):
                return "JSON 序列化失败：\(detail)"
            case .invalidIndent:
                return "缩进空格数必须在 0...16 之间"
            case .lossyRewrite(let detail):
                return "格式化会丢失或改写输入信息：\(detail)"
            }
        }
    }

    /// 格式化结果 + 非致命警告（allowLossy 模式）
    public struct Output: Sendable {
        public let text: String
        public let warning: String?

        public init(text: String, warning: String?) {
            self.text = text
            self.warning = warning
        }
    }

    /// 格式化：严格模式，会丢失/改写信息时抛出 FormatError.lossyRewrite
    public static func format(_ input: String, indent: Int) throws -> String {
        try transform(input, indent: indent, allowLossy: false).text
    }

    /// 格式化：允许有损往返，并在 warning 中返回丢失/改写说明
    public static func formatAllowLossy(_ input: String, indent: Int) throws -> Output {
        try transform(input, indent: indent, allowLossy: true)
    }

    /// 压缩：严格模式，会丢失/改写信息时抛出 FormatError.lossyRewrite
    public static func minify(_ input: String) throws -> String {
        try transform(input, indent: nil, allowLossy: false).text
    }

    /// 压缩：允许有损往返，并在 warning 中返回丢失/改写说明
    public static func minifyAllowLossy(_ input: String) throws -> Output {
        try transform(input, indent: nil, allowLossy: true)
    }

    /// 仅检测输入是否会因往返改写而丢失信息，返回警告文本；解析/扫描失败会抛错
    public static func lossyRewriteWarning(for input: String) throws -> String? {
        try transform(input, indent: 2, allowLossy: true).warning
    }

    /// 单次解析 + 单次序列化完成转换与有损检测
    private static func transform(_ input: String, indent: Int?, allowLossy: Bool) throws -> Output {
        if let indent {
            guard (0...16).contains(indent) else { throw FormatError.invalidIndent }
        }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw FormatError.emptyInput }
        let object = try parse(trimmed)
        let inputInfo = scanJSONTokenInfo(trimmed)
        let options: JSONSerialization.WritingOptions = indent == nil
            ? [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]
            : [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]
        var outString = try serialize(object, options: options)
        if let indent {
            outString = convertIndent(outString, to: indent)
        }

        var reasons: [String] = []
        if let inputInfo {
            if inputInfo.hasDuplicateKeys {
                reasons.append("重复键会被合并（保留最后一个）")
            }
            if containsNormalizedNumber(inputInfo.numbers) {
                reasons.append("数字写法会被规范化（如 1.0 / 1e2）")
            }
        } else {
            // parse 已成功但扫描失败：不能当作无损
            reasons.append("无法扫描输入以验证是否保真")
        }
        let warning = reasons.isEmpty ? nil : "提示：\(reasons.joined(separator: "；"))。"
        if let warning, !allowLossy {
            throw FormatError.lossyRewrite(warning)
        }
        return Output(text: outString, warning: warning)
    }

    /// 统一解析入口：UTF-8 编码、JSON 解析并包装错误
    private static func parse(_ trimmed: String) throws -> Any {
        guard let data = trimmed.data(using: .utf8) else {
            throw FormatError.invalidJSON("无法按 UTF-8 编码输入")
        }
        do {
            return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw FormatError.invalidJSON(error.localizedDescription)
        }
    }

    /// 统一序列化入口：包装序列化与非 UTF-8 错误
    private static func serialize(_ object: Any, options: JSONSerialization.WritingOptions) throws -> String {
        let outData: Data
        do {
            outData = try JSONSerialization.data(withJSONObject: object, options: options)
        } catch {
            throw FormatError.serializeFailed(error.localizedDescription)
        }
        guard let outString = String(data: outData, encoding: .utf8) else {
            throw FormatError.serializeFailed("序列化结果无法按 UTF-8 解码")
        }
        return outString
    }

    /// 把 JSONSerialization 的 2 空格缩进转换为目标缩进
    private static func convertIndent(_ json: String, to indent: Int) -> String {
        guard indent != 2 else { return json }
        let target = String(repeating: " ", count: indent)
        let source = "  "
        var result = ""
        for line in json.split(separator: "\n", omittingEmptySubsequences: false) {
            var leading = 0
            var idx = line.startIndex
            while idx < line.endIndex, line[idx] == " " {
                leading += 1
                idx = line.index(after: idx)
            }
            let levels = leading / source.count
            result += String(repeating: target, count: levels)
            result += line[idx...]
            result += "\n"
        }
        if result.hasSuffix("\n") {
            result.removeLast()
        }
        return result
    }

    // MARK: - 轻量 JSON token 扫描（有损检测）

    private struct JSONTokenInfo {
        var numbers: [String]
        var hasDuplicateKeys: Bool
    }

    /// 判断数字字面量是否会被 JSONSerialization 规范化；无法验证时按有损处理
    private static func containsNormalizedNumber(_ tokens: [String]) -> Bool {
        let safeIntegerBound: Int64 = 9_007_199_254_740_992
        for token in Set(tokens) {
            if token == "-0" { return true }
            if let intValue = Int64(token), intValue.magnitude <= safeIntegerBound {
                continue
            }
            if token.contains("e") || token.contains("E") {
                guard let normalized = normalizedNumberLiteral(token) else { return true }
                if normalized != token { return true }
            } else if token.contains(".") {
                if !isCanonicalDecimalLiteral(token) { return true }
            } else {
                // 超出精确整数范围的整数字面量：验证往返是否改变写法，失败视为不可信
                guard let normalized = normalizedNumberLiteral(token) else { return true }
                if normalized != token { return true }
            }
        }
        return false
    }

    /// 判断无指数十进制字面量是否已是 JSONSerialization 的规范写法（1.0/1.2300 等非规范）
    private static func isCanonicalDecimalLiteral(_ token: String) -> Bool {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let integerPart = parts[0]
        let fractionPart = parts[1]
        guard !fractionPart.isEmpty, fractionPart.last != "0",
              fractionPart.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return false }
        let digits = integerPart.hasPrefix("-") ? integerPart.dropFirst() : integerPart
        guard !digits.isEmpty, digits.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return false }
        if digits.count > 1, digits.first == "0" { return false }
        return true
    }

    /// 数字 token 经 JSONSerialization 往返后的文本；解析/序列化失败返回 nil
    private static func normalizedNumberLiteral(_ token: String) -> String? {
        guard let data = token.data(using: .utf8) else { return nil }
        do {
            let object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            let normalizedData = try JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
            return String(data: normalizedData, encoding: .utf8)
        } catch {
            return nil
        }
    }

    /// 迭代扫描 JSON 的 UTF-8 字节：提取数字字面量、检测重复键，避免递归导致栈溢出
    private static func scanJSONTokenInfo(_ json: String) -> JSONTokenInfo? {
        let bytes = Array(json.utf8)
        var index = 0
        var numbers: [String] = []
        var hasDuplicate = false

        struct Frame {
            let isObject: Bool
            var keys: Set<String>
            var expectingKey: Bool
        }
        var stack: [Frame] = []

        func isWhitespace(_ b: UInt8) -> Bool {
            b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D
        }

        func skipWhitespace() {
            while index < bytes.count, isWhitespace(bytes[index]) { index += 1 }
        }

        func hexValue(_ b: UInt8) -> UInt32? {
            switch b {
            case 0x30...0x39: return UInt32(b - 0x30)
            case 0x41...0x46: return UInt32(b - 0x41 + 10)
            case 0x61...0x66: return UInt32(b - 0x61 + 10)
            default: return nil
            }
        }

        func parseHex4() -> UInt32? {
            guard index + 4 <= bytes.count else { return nil }
            var value: UInt32 = 0
            for _ in 0..<4 {
                guard let digit = hexValue(bytes[index]) else { return nil }
                value = (value << 4) | digit
                index += 1
            }
            return value
        }

        /// 跳过字符串字面量而不解码（用于非 key 的字符串值）
        func skipString() -> Bool {
            guard index < bytes.count, bytes[index] == 0x22 else { return false }
            index += 1
            while index < bytes.count {
                let b = bytes[index]
                index += 1
                if b == 0x22 { return true }
                if b == 0x5C {
                    guard index < bytes.count else { return false }
                    index += 1
                }
            }
            return false
        }

        // 解析并解码 JSON 字符串（含转义与代理对），index 推进到闭合引号之后
        func parseString() -> String? {
            guard index < bytes.count, bytes[index] == 0x22 else { return nil }
            index += 1
            var output: [UInt8] = []
            while index < bytes.count {
                let b = bytes[index]
                index += 1
                if b == 0x22 {
                    return String(decoding: output, as: UTF8.self)
                }
                if b == 0x5C {
                    guard index < bytes.count else { return nil }
                    let esc = bytes[index]
                    index += 1
                    switch esc {
                    case 0x22, 0x5C, 0x2F: output.append(esc)
                    case 0x62: output.append(0x08)
                    case 0x66: output.append(0x0C)
                    case 0x6E: output.append(0x0A)
                    case 0x72: output.append(0x0D)
                    case 0x74: output.append(0x09)
                    case 0x75:
                        guard let unit = parseHex4() else { return nil }
                        var scalarValue = unit
                        if (0xD800...0xDBFF).contains(unit) {
                            guard index + 6 <= bytes.count,
                                  bytes[index] == 0x5C,
                                  bytes[index + 1] == 0x75 else { return nil }
                            index += 2
                            guard let low = parseHex4(), (0xDC00...0xDFFF).contains(low) else { return nil }
                            scalarValue = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
                        }
                        guard let scalar = UnicodeScalar(scalarValue) else { return nil }
                        output.append(contentsOf: String(scalar).utf8)
                    default:
                        return nil
                    }
                } else {
                    output.append(b)
                }
            }
            return nil
        }

        while index < bytes.count {
            skipWhitespace()
            guard index < bytes.count else { break }
            let b = bytes[index]
            switch b {
            case 0x7B: // {
                stack.append(Frame(isObject: true, keys: [], expectingKey: true))
                index += 1
            case 0x5B: // [
                stack.append(Frame(isObject: false, keys: [], expectingKey: false))
                index += 1
            case 0x7D, 0x5D: // } ]
                guard !stack.isEmpty else { return nil }
                stack.removeLast()
                index += 1
            case 0x3A: // :
                if !stack.isEmpty, stack[stack.count - 1].isObject {
                    stack[stack.count - 1].expectingKey = false
                }
                index += 1
            case 0x2C: // ,
                if !stack.isEmpty, stack[stack.count - 1].isObject {
                    stack[stack.count - 1].expectingKey = true
                }
                index += 1
            case 0x22: // "
                let isKey = !stack.isEmpty && stack[stack.count - 1].isObject && stack[stack.count - 1].expectingKey
                if isKey {
                    guard let decoded = parseString() else { return nil }
                    let lastIndex = stack.count - 1
                    if !stack[lastIndex].keys.insert(decoded).inserted {
                        hasDuplicate = true
                    }
                } else if !skipString() {
                    return nil
                }
            default:
                if b == 0x2D || (0x30...0x39).contains(b) {
                    let start = index
                    while index < bytes.count {
                        let c = bytes[index]
                        if (0x30...0x39).contains(c) || c == 0x2E || c == 0x65 || c == 0x45 || c == 0x2B || c == 0x2D {
                            index += 1
                        } else {
                            break
                        }
                    }
                    numbers.append(String(decoding: bytes[start..<index], as: UTF8.self))
                } else if (0x61...0x7A).contains(b) {
                    while index < bytes.count, (0x61...0x7A).contains(bytes[index]) { index += 1 }
                } else {
                    return nil
                }
            }
        }
        guard stack.isEmpty else { return nil }
        return JSONTokenInfo(numbers: numbers, hasDuplicateKeys: hasDuplicate)
    }
}
