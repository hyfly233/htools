//
//  YamlConverter.swift
//  HLogic
//
//  Created by fly hy on 8/5/26.
//

import Foundation

// MARK: - JSON ↔ YAML 转换（自研最小 YAML 子集）

/// JSON ↔ YAML 转换工具。
///
/// **支持的子集**：
/// - 缩进式 block mapping（`key: value`）
/// - 缩进式 block sequence（`- item`）
/// - 标量类型推断：数字 / 布尔 / null / 字符串
/// - `#` 注释（整行与行尾）
/// - 双引号字符串（含转义）
///
/// **不支持**（输入含则报错，绝不静默错解）：
/// - 锚点 / 别名 / 标签（`&a`、`*a`、`!!type`）
/// - 多行块标量（`|`、`>`）
/// - 流式内联（`{a: 1}`、`[1, 2]` 作为值）、多文档（`---`）
///
/// 内部统一用 JSONSerialization 的 Any（字典/数组/标量）作为中间表示。
public enum YamlConverter {
    // MARK: - 错误

    public enum ConvertError: LocalizedError {
        case emptyInput
        case invalidJSON(String)
        case unsupportedYAML(String)
        case malformedYAML(String)

        public var errorDescription: String? {
            switch self {
            case .emptyInput:
                return "输入为空"
            case .invalidJSON(let detail):
                return "JSON 解析失败：\(detail)"
            case .unsupportedYAML(let feature):
                return "暂不支持的 YAML 特性：\(feature)"
            case .malformedYAML(let detail):
                return "YAML 解析失败：\(detail)"
            }
        }
    }

    // MARK: - 对外 API

    /// JSON 文本 → YAML 文本
    public static func jsonToYaml(_ json: String) throws -> String {
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ConvertError.emptyInput }

        guard let data = trimmed.data(using: .utf8) else {
            throw ConvertError.invalidJSON("无法按 UTF-8 编码")
        }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw ConvertError.invalidJSON(error.localizedDescription)
        }

        // 顶层标量直接输出（YAML 标量即其自身）
        guard object is [String: Any] || object is [Any] else {
            return yamlScalar(object)
        }
        return try emitBlock(object, indentLevel: 0).joined(separator: "\n")
    }

    /// YAML 文本 → JSON 文本
    public static func yamlToJson(_ yaml: String) throws -> String {
        let trimmed = yaml.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ConvertError.emptyInput }

        let object = try parseBlock(yaml)
        let data: Data
        do {
            data = try JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])
        } catch {
            throw ConvertError.malformedYAML("JSON 序列化失败：\(error.localizedDescription)")
        }
        guard let json = String(data: data, encoding: .utf8) else {
            throw ConvertError.malformedYAML("序列化失败")
        }
        return json
    }

    // MARK: - JSON → YAML 发射

    /// 递归发射 block 结构（返回多行）
    private static func emitBlock(_ object: Any, indentLevel: Int) throws -> [String] {
        let indent = String(repeating: " ", count: indentLevel * 2)

        if let dict = object as? [String: Any] {
            // 空字典输出 {}（YAML 空映射）
            guard !dict.isEmpty else { return ["{}"] }
            // 字典按 key 排序，输出稳定
            let keys = dict.keys.sorted()
            var lines: [String] = []
            for key in keys {
                let value = dict[key]!
                if let nestedDict = value as? [String: Any] {
                    if nestedDict.isEmpty {
                        lines.append("\(indent)\(yamlKey(key)): {}")
                    } else {
                        lines.append("\(indent)\(yamlKey(key)):")
                        lines.append(contentsOf: try emitBlock(nestedDict, indentLevel: indentLevel + 1))
                    }
                } else if let nestedArray = value as? [Any] {
                    if nestedArray.isEmpty {
                        lines.append("\(indent)\(yamlKey(key)): []")
                    } else {
                        lines.append("\(indent)\(yamlKey(key)):")
                        lines.append(contentsOf: try emitBlock(nestedArray, indentLevel: indentLevel + 1))
                    }
                } else {
                    lines.append("\(indent)\(yamlKey(key)): \(yamlScalar(value))")
                }
            }
            return lines
        }

        if let array = object as? [Any] {
            // 空数组输出 []（YAML 空序列）
            guard !array.isEmpty else { return ["[]"] }
            var lines: [String] = []
            for item in array {
                if let nestedDict = item as? [String: Any] {
                    if nestedDict.isEmpty {
                        lines.append("\(indent)- {}")
                    } else {
                        lines.append("\(indent)-")
                        lines.append(contentsOf: try emitBlock(nestedDict, indentLevel: indentLevel + 1))
                    }
                } else if let nestedArray = item as? [Any] {
                    if nestedArray.isEmpty {
                        lines.append("\(indent)- []")
                    } else {
                        lines.append("\(indent)-")
                        lines.append(contentsOf: try emitBlock(nestedArray, indentLevel: indentLevel + 1))
                    }
                } else {
                    lines.append("\(indent)- \(yamlScalar(item))")
                }
            }
            return lines
        }

        // 标量（调用方保证不走这里）
        return ["\(indent)\(yamlScalar(object))"]
    }

    /// 标量 → YAML 标量文本
    private static func yamlScalar(_ value: Any) -> String {
        switch value {
        case let str as String:
            return yamlString(str)
        case let num as NSNumber:
            // 区分布尔与数字
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return num.boolValue ? "true" : "false"
            }
            return num.stringValue
        case is NSNull:
            return "null"
        default:
            return "\(value)"
        }
    }

    /// 字符串转 YAML：含特殊字符时加双引号并转义
    private static func yamlString(_ str: String) -> String {
        let lowered = str.lowercased()
        let specialPrefixes: Set<Character> = [
            "-", "?", ":", ",", "[", "]", "{", "}", "&", "*", "!", "|", ">",
            "%", "@", "`", "#", "\"", "'",
        ]
        let hasControlOrLineSeparator = str.unicodeScalars.contains { scalar in
            scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value) || scalar.value == 0x2028 || scalar.value == 0x2029
        }
        let needsQuote = str.isEmpty
            || str.contains(": ")
            || str.hasSuffix(":")
            || str.contains(" #")
            || hasControlOrLineSeparator
            || str.first.map { $0.isWhitespace || specialPrefixes.contains($0) } == true
            || str.last?.isWhitespace == true
            || str.contains("\"")
            || str.contains("'")
            || lowered == "true" || lowered == "false" || lowered == "null"
            || str == "~"
            || ["yes", "no", "on", "off", "y", "n", ".inf", "+.inf", "-.inf", ".nan"].contains(lowered)
            || lowered.hasPrefix("0x") || lowered.hasPrefix("0o") || lowered.hasPrefix("0b")
            || Double(str) != nil
        guard needsQuote else { return str }
        // 双引号转义（与 unescapeDoubleQuoted 对齐），控制字符/行分隔符转 Unicode 转义
        var escaped = ""
        for scalar in str.unicodeScalars {
            switch scalar.value {
            case 0x5C: escaped += "\\\\"
            case 0x22: escaped += "\\\""
            case 0x0A: escaped += "\\n"
            case 0x0D: escaped += "\\r"
            case 0x09: escaped += "\\t"
            case 0x00: escaped += "\\0"
            case 0x08: escaped += "\\b"
            case 0x0C: escaped += "\\f"
            case 0x00..<0x20, 0x7F...0x9F, 0x2028, 0x2029:
                escaped += String(format: "\\u%04X", scalar.value)
            default:
                escaped.unicodeScalars.append(scalar)
            }
        }
        return "\"\(escaped)\""
    }

    /// 字典 key 转 YAML：绝大多数 key 不需要引号，含特殊字符才引号
    private static func yamlKey(_ key: String) -> String {
        yamlString(key)
    }

    // MARK: - YAML → JSON 解析

    /// 预解析行：缩进 + 内容
    private struct Line {
        let indent: Int
        let content: String
    }

    /// 预解析：去除注释与空行，保留缩进
    private static func parseBlock(_ yaml: String) throws -> Any {
        // 1) 逐行：剔除注释（# 前导的整行、以及行内 #），记录缩进
        var lines: [Line] = []
        for raw in yaml.components(separatedBy: "\n") {
            let stripped = raw.replacingOccurrences(of: "\r", with: "")
            // YAML 缩进只允许空格；Tab 缩进显式报错
            var indent = 0
            var indentChars = 0
            for ch in stripped {
                if ch == " " {
                    indent += 1
                    indentChars += 1
                } else if ch == "\t" {
                    throw ConvertError.malformedYAML("缩进不能使用 Tab")
                } else {
                    break
                }
            }
            let body = String(stripped.dropFirst(indentChars))
            guard !body.isEmpty else { continue }

            // 剔除注释：整行以 # 开头跳过；行内 # 前有空白才视为注释
            if body.hasPrefix("#") { continue }
            let content = stripInlineComment(body)
            guard !content.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            lines.append(Line(indent: indent, content: content))
        }
        guard !lines.isEmpty else { throw ConvertError.emptyInput }

        // 2) 递归解析
        var index = 0
        let root = try parseNode(lines: &lines, index: &index, minIndent: lines[0].indent, depth: 0)
        guard index >= lines.count else {
            throw ConvertError.malformedYAML("存在无法解析的残留内容")
        }
        return root
    }

    /// 判断引号是否位于标量/key 起始：仅行首、映射冒号后、或纯序列破折号后
    /// 避免 `it's`、`a - 'b # c` 这类普通标量中的引号被误当成引号区间开头
    private static func isQuoteTokenStart(_ chars: [Character], at index: Int) -> Bool {
        var j = index - 1
        while j >= 0, chars[j] == " " || chars[j] == "\t" {
            j -= 1
        }
        guard j >= 0 else { return true }
        if chars[j] == ":" { return true }
        if chars[j] == "-" {
            return chars[0...j].allSatisfy { $0 == " " || $0 == "-" }
        }
        return false
    }

    /// 行内注释剔除：空白后的 # 视为注释起始（引号与转义字符内除外）
    private static func stripInlineComment(_ line: String) -> String {
        var inDoubleQuote = false
        var inSingleQuote = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inDoubleQuote {
                if ch == "\\", i + 1 < chars.count {
                    i += 2
                    continue
                }
                if ch == "\"" { inDoubleQuote = false }
            } else if inSingleQuote {
                if ch == "'" {
                    if i + 1 < chars.count, chars[i + 1] == "'" {
                        i += 2
                        continue
                    }
                    inSingleQuote = false
                }
            } else if ch == "\"", isQuoteTokenStart(chars, at: i) {
                inDoubleQuote = true
            } else if ch == "'", isQuoteTokenStart(chars, at: i) {
                inSingleQuote = true
            } else if ch == "#", i == 0 || chars[i - 1] == " " || chars[i - 1] == "\t" {
                return String(chars[..<i])
            }
            i += 1
        }
        return line
    }

    private static let maxDepth = 128

    /// 递归解析一个节点（block mapping / block sequence / 标量）
    private static func parseNode(lines: inout [Line], index: inout Int, minIndent: Int, depth: Int) throws -> Any {
        guard depth <= maxDepth else {
            throw ConvertError.malformedYAML("嵌套层级过深（最多 \(maxDepth) 层）")
        }
        guard index < lines.count else {
            throw ConvertError.malformedYAML("意外结束")
        }
        let first = lines[index]
        guard first.indent >= minIndent else {
            throw ConvertError.malformedYAML("缩进错误")
        }
        let content = first.content.trimmingCharacters(in: .whitespaces)

        // 顶层流式内联 / 多文档标记：只允许精确的空容器 {} / []
        if content.hasPrefix("{") || content.hasPrefix("[")
            || content.hasPrefix("---") || content.hasPrefix("%") {
            if content == "{}" || content == "[]" {
                index += 1
                return try parseScalar(content)
            }
            throw ConvertError.unsupportedYAML("流式内联或多文档（\(content)）")
        }

        // block sequence：以 "- " 或裸 "-" 开头
        if content == "-" || content.hasPrefix("- ") {
            return try parseSequence(lines: &lines, index: &index, indent: first.indent, depth: depth + 1)
        }
        // block mapping：含 key: 分隔
        if findMappingColon(content) != nil {
            return try parseMapping(lines: &lines, index: &index, indent: first.indent, depth: depth + 1)
        }
        // 标量（顶层单值）
        index += 1
        return try parseScalar(content)
    }

    /// 解析 block mapping（同一缩进下的 key: value 行序列）
    private static func parseMapping(lines: inout [Line], index: inout Int, indent: Int, depth: Int) throws -> [String: Any] {
        var dict: [String: Any] = [:]
        while index < lines.count {
            let line = lines[index]
            guard line.indent == indent else { break }  // 更深的缩进由嵌套调用处理
            guard let colonIndex = findMappingColon(line.content) else { break }

            let key = line.content[..<colonIndex].trimmingCharacters(in: .whitespaces)
            let keyValue = try unquoteKey(String(key))
            let rest = line.content[line.content.index(after: colonIndex)...]
                .trimmingCharacters(in: .whitespaces)

            index += 1

            if rest.isEmpty {
                // 值在下一行（嵌套结构）
                let value: Any
                if index < lines.count, lines[index].indent > indent {
                    value = try parseNode(lines: &lines, index: &index, minIndent: lines[index].indent, depth: depth + 1)
                } else {
                    value = NSNull()
                }
                try assign(value, forKey: keyValue, into: &dict)
            } else {
                // 检查是否含 YAML 特殊块标记
                if rest == "|" || rest == ">" || rest.hasPrefix("|") || rest.hasPrefix(">") {
                    throw ConvertError.unsupportedYAML("多行块标量（\(rest)）")
                }
                if rest.hasPrefix("&") || rest.hasPrefix("*") || rest.hasPrefix("!") {
                    throw ConvertError.unsupportedYAML("锚点/别名/标签（\(rest)）")
                }
                try assign(try parseScalar(rest), forKey: keyValue, into: &dict)
            }
        }
        return dict
    }

    /// 写入映射键并拒绝重复键（YAML 映射要求 key 唯一）
    private static func assign(_ value: Any, forKey key: String, into dict: inout [String: Any]) throws {
        guard dict[key] == nil else {
            throw ConvertError.malformedYAML("存在重复的键：\(key)")
        }
        dict[key] = value
    }

    /// 解析 block sequence（同一缩进下的 - item 行序列）
    private static func parseSequence(lines: inout [Line], index: inout Int, indent: Int, depth: Int) throws -> [Any] {
        var array: [Any] = []
        while index < lines.count {
            let line = lines[index]
            guard line.indent == indent else { break }
            guard line.content == "-" || line.content.hasPrefix("- ") else { break }

            let afterDash = line.content.dropFirst()
            var spacesAfterDash = 0
            for ch in afterDash {
                if ch == " " { spacesAfterDash += 1 } else { break }
            }
            let itemIndent = indent + 1 + spacesAfterDash
            let rest = line.content == "-"
                ? ""
                : String(afterDash.dropFirst(spacesAfterDash)).trimmingCharacters(in: .whitespaces)
            index += 1

            if rest.isEmpty {
                // 嵌套结构在下一行
                if index < lines.count, lines[index].indent > indent {
                    array.append(try parseNode(lines: &lines, index: &index, minIndent: lines[index].indent, depth: depth + 1))
                } else {
                    array.append(NSNull())
                }
            } else {
                if rest == "|" || rest == ">" || rest.hasPrefix("|") || rest.hasPrefix(">") {
                    throw ConvertError.unsupportedYAML("多行块标量（\(rest)）")
                }
                if rest.hasPrefix("&") || rest.hasPrefix("*") || rest.hasPrefix("!") {
                    throw ConvertError.unsupportedYAML("锚点/别名/标签（\(rest)）")
                }
                // 流式内联整体交给 parseScalar 处理（精确 {} / [] 支持，其余报错）
                if rest.hasPrefix("{") || rest.hasPrefix("[") {
                    array.append(try parseScalar(rest))
                } else if rest == "-" || rest.hasPrefix("- ") || findMappingColon(rest) != nil {
                    // 内联映射/嵌套序列：用局部子数组解析本 item 的后续行，
                    // 避免 lines.insert 造成大序列 O(N^2) 搬移，并按实际 key 列缩进对齐
                    var itemLines = [Line(indent: itemIndent, content: rest)]
                    while index < lines.count, lines[index].indent > indent {
                        itemLines.append(lines[index])
                        index += 1
                    }
                    var localIndex = 0
                    let item = try parseNode(lines: &itemLines, index: &localIndex, minIndent: itemIndent, depth: depth + 1)
                    guard localIndex >= itemLines.count else {
                        throw ConvertError.malformedYAML("存在无法解析的残留内容")
                    }
                    array.append(item)
                } else {
                    array.append(try parseScalar(rest))
                }
            }
        }
        return array
    }

    /// 查找 mapping 冒号（忽略引号内与转义字符中的冒号）
    private static func findMappingColon(_ line: String) -> String.Index? {
        var inDoubleQuote = false
        var inSingleQuote = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inDoubleQuote {
                if ch == "\\", i + 1 < chars.count {
                    i += 2
                    continue
                }
                if ch == "\"" { inDoubleQuote = false }
            } else if inSingleQuote {
                if ch == "'" {
                    if i + 1 < chars.count, chars[i + 1] == "'" {
                        i += 2
                        continue
                    }
                    inSingleQuote = false
                }
            } else if ch == "\"", isQuoteTokenStart(chars, at: i) {
                inDoubleQuote = true
            } else if ch == "'", isQuoteTokenStart(chars, at: i) {
                inSingleQuote = true
            } else if ch == ":" {
                // 冒号后需为空白或行尾（避免 URL 等 `http://` 误判）
                if i + 1 >= chars.count || chars[i + 1] == " " || chars[i + 1] == "\t" {
                    return line.index(line.startIndex, offsetBy: i)
                }
            }
            i += 1
        }
        return nil
    }

    /// 标量解析：类型推断
    private static func parseScalar(_ raw: String) throws -> Any {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)

        // 流式内联 / 多文档标记：仅支持精确空容器，其余拒绝
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            if trimmed == "{}" { return [String: Any]() }
            if trimmed == "[]" { return [Any]() }
            throw ConvertError.unsupportedYAML("流式内联（\(trimmed)）")
        }
        if trimmed.hasPrefix("---") || trimmed.hasPrefix("%") {
            throw ConvertError.unsupportedYAML("多文档或 YAML 指令（\(trimmed)）")
        }
        if trimmed.hasPrefix("|") || trimmed.hasPrefix(">") {
            throw ConvertError.unsupportedYAML("多行块标量（\(trimmed)）")
        }
        if trimmed.hasPrefix("&") || trimmed.hasPrefix("*") || trimmed.hasPrefix("!") {
            throw ConvertError.unsupportedYAML("锚点/别名/标签（\(trimmed)）")
        }

        // 引号字符串：严格检查闭合与尾随 token
        if trimmed.hasPrefix("\"") {
            let inner = try parseQuotedScalar(trimmed, quote: "\"")
            return try unescapeDoubleQuoted(inner)
        }
        if trimmed.hasPrefix("'") {
            let inner = try parseQuotedScalar(trimmed, quote: "'")
            return inner.replacingOccurrences(of: "''", with: "'")
        }

        switch trimmed {
        case "null", "Null", "NULL", "~":
            return NSNull()
        case "true", "True", "TRUE":
            return true
        case "false", "False", "FALSE":
            return false
        default:
            break
        }

        // 数字：整数 / 有限浮点（inf / nan / 溢出保持字符串）
        if let int = Int(trimmed) {
            return int
        }
        if isIntegerLiteral(trimmed) {
            // 超出 Int64 的整数拒绝而非静默转成不精确 Double
            throw ConvertError.malformedYAML("整数超出 Int64 范围（\(trimmed)）")
        }
        if let double = Double(trimmed), double.isFinite {
            return double
        }

        return trimmed
    }

    /// 解析带引号标量，要求闭合引号且闭合后只能有空白
    private static func parseQuotedScalar(_ text: String, quote: Character) throws -> String {
        let chars = Array(text)
        guard chars.count >= 2, chars[0] == quote else {
            throw ConvertError.malformedYAML("引号字符串格式错误（\(text)）")
        }
        var i = 1
        var inner = ""
        while i < chars.count {
            let ch = chars[i]
            if quote == "\"" {
                if ch == "\\" {
                    guard i + 1 < chars.count else {
                        throw ConvertError.malformedYAML("双引号字符串以未完成转义结尾")
                    }
                    inner.append(ch)
                    inner.append(chars[i + 1])
                    i += 2
                    continue
                }
                if ch == "\"" {
                    let remainder = String(chars[(i + 1)...]).trimmingCharacters(in: .whitespaces)
                    guard remainder.isEmpty else {
                        throw ConvertError.malformedYAML("双引号字符串后存在多余内容（\(remainder)）")
                    }
                    return inner
                }
            } else {
                if ch == "'" {
                    if i + 1 < chars.count, chars[i + 1] == "'" {
                        inner.append("''")
                        i += 2
                        continue
                    }
                    let remainder = String(chars[(i + 1)...]).trimmingCharacters(in: .whitespaces)
                    guard remainder.isEmpty else {
                        throw ConvertError.malformedYAML("单引号字符串后存在多余内容（\(remainder)）")
                    }
                    return inner
                }
            }
            inner.append(ch)
            i += 1
        }
        throw ConvertError.malformedYAML("引号字符串未闭合（\(text)）")
    }

    /// 判断标量是否是纯整数写法（允许正负号与 ASCII 数字）
    private static func isIntegerLiteral(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        var chars = Array(text)
        if chars.first == "+" || chars.first == "-" {
            chars.removeFirst()
        }
        return !chars.isEmpty && chars.allSatisfy { $0 >= "0" && $0 <= "9" }
    }

    /// 双引号字符串转义还原；支持常用 JSON/YAML 转义，未知转义报错
    private static func unescapeDoubleQuoted(_ s: String) throws -> String {
        var result = ""
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\\", i + 1 < chars.count {
                let next = chars[i + 1]
                switch next {
                case "n": result.append("\n"); i += 2
                case "t": result.append("\t"); i += 2
                case "r": result.append("\r"); i += 2
                case "\"": result.append("\""); i += 2
                case "\\": result.append("\\"); i += 2
                case "/": result.append("/"); i += 2
                case "b": result.append("\u{08}"); i += 2
                case "f": result.append("\u{0C}"); i += 2
                case "0": result.append("\0"); i += 2
                case "u", "x", "U":
                    let digitsCount: Int
                    switch next {
                    case "u": digitsCount = 4
                    case "x": digitsCount = 2
                    default: digitsCount = 8
                    }
                    let start = i + 2
                    let end = start + digitsCount
                    guard end <= chars.count else {
                        throw ConvertError.malformedYAML("转义序列 \\\(next) 长度不足")
                    }
                    let digits = String(chars[start..<end])
                    guard digits.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x46) || ($0 >= 0x61 && $0 <= 0x66) }),
                          let value = UInt32(digits, radix: 16),
                          let scalar = UnicodeScalar(value) else {
                        throw ConvertError.malformedYAML("非法 Unicode 转义 \\\(next)\(digits)")
                    }
                    result.append(Character(scalar))
                    i = end
                default:
                    throw ConvertError.unsupportedYAML("不支持的转义序列 \\\(next)")
                }
            } else if ch == "\\" {
                throw ConvertError.malformedYAML("双引号字符串以未完成转义结尾")
            } else {
                result.append(ch)
                i += 1
            }
        }
        return result
    }

    /// key 去引号：引号 key 与标量值走同一套闭合/转义校验
    private static func unquoteKey(_ key: String) throws -> String {
        let t = key.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("&") || t.hasPrefix("*") || t.hasPrefix("!") {
            throw ConvertError.unsupportedYAML("锚点/别名/标签（\(t)）")
        }
        if t.hasPrefix("\"") {
            let inner = try parseQuotedScalar(t, quote: "\"")
            return try unescapeDoubleQuoted(inner)
        }
        if t.hasPrefix("'") {
            let inner = try parseQuotedScalar(t, quote: "'")
            return inner.replacingOccurrences(of: "''", with: "'")
        }
        return t
    }
}
