//
//  ToolRegistry.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import os

// MARK: - 工具注册表

/// 静态工具目录：分类 → 工具列表
///
/// 每个工具只在对应分类数组中登记一次，避免重复维护导致遗漏；
/// 侧边栏只消费元数据（name/icon/keywords），工具视图通过 `factory` 懒加载（M2）。
/// 侧边栏分组（Identifiable，避免依赖 tuple key-path）
struct ToolSection: Identifiable {
    let category: ToolCategory
    let tools: [ToolDefinition]

    var id: String { category.id }
}

enum ToolRegistry {
    private static let logger = Logger(subsystem: "com.hyfly.htools", category: "ToolRegistry")

    /// 按分类分组后的工具列表（保持分类注册顺序）
    static let toolsByCategory: [ToolSection] = {
        let convertersTools: [ToolDefinition] = [
            ToolDefinition(
                id: "base64",
                name: "Base64 编解码",
                icon: "arrow.left.arrow.right.circle",
                category: .converters,
                keywords: ["base64", "编码", "解码", "encode", "decode", "urlsafe"],
                description: "Base64 字符串编解码，支持标准与 URL 安全两种模式",
                factory: { AnyView(Base64Tool()) }
            ),

            ToolDefinition(
                id: "url-codec",
                name: "URL 编解码",
                icon: "link",
                category: .converters,
                keywords: ["url", "percent", "编码", "解码", "encode", "decode", "query"],
                description: "URL 百分号编码/解码，支持整体 URL 与查询参数两种模式",
                factory: { AnyView(URLCodecTool()) }
            ),

            ToolDefinition(
                id: "base-number",
                name: "数字进制转换",
                icon: "number",
                category: .converters,
                keywords: ["进制", "base", "binary", "hex", "octal", "decimal", "2", "8", "10", "16"],
                description: "数字进制互转：二进制 / 八进制 / 十进制 / 十六进制",
                factory: { AnyView(BaseNumberTool()) }
            ),

            ToolDefinition(
                id: "html-entity",
                name: "HTML 实体编解码",
                icon: "chevron.left.forwardslash.chevron.right",
                category: .converters,
                keywords: ["html", "entity", "实体", "escape", "unescape", "&amp;"],
                description: "HTML 实体编解码，支持命名实体与数字实体（&#65; / &#x41;）",
                factory: { AnyView(HTMLEntityTool()) }
            ),

        ]
        let cryptoTools: [ToolDefinition] = [
            ToolDefinition(
                id: "uuid-generator",
                name: "UUID 生成器",
                icon: "number.square",
                category: .crypto,
                keywords: ["uuid", "guid", "v4", "生成器", "generator"],
                description: "批量生成 UUID v4，支持大小写切换",
                factory: { AnyView(UUIDGeneratorTool()) }
            ),

            ToolDefinition(
                id: "jwt-decoder",
                name: "JWT 解码",
                icon: "key.horizontal",
                category: .crypto,
                keywords: ["jwt", "token", "解码", "decode", "header", "payload", "签名"],
                description: "JWT 三段式解码：header / payload / 签名（不验签）",
                factory: { AnyView(JwtDecoderTool()) }
            ),

            ToolDefinition(
                id: "hmac-calculator",
                name: "HMAC 生成",
                icon: "checkmark.shield",
                category: .crypto,
                keywords: ["hmac", "消息认证", "sha256", "sha512", "mac", "密钥"],
                description: "HMAC-SHA256 / SHA-512 消息认证码计算",
                factory: { AnyView(HmacCalculatorTool()) }
            ),

            ToolDefinition(
                id: "password-generator",
                name: "密码生成器",
                icon: "key",
                category: .crypto,
                keywords: ["密码", "password", "生成", "强度", "entropy", "熵"],
                description: "安全随机密码生成，含熵与强度分析",
                factory: { AnyView(PasswordGeneratorTool()) }
            ),

            ToolDefinition(
                id: "qr-code",
                name: "二维码生成",
                icon: "qrcode",
                category: .crypto,
                keywords: ["二维码", "qr", "code", "生成", "wifi"],
                description: "文本 / URL 生成二维码 PNG，尺寸与纠错级别可选",
                factory: { AnyView(QRCodeTool()) }
            ),

            ToolDefinition(
                id: "hash-calculator",
                name: "Hash 计算",
                icon: "number.circle",
                category: .crypto,
                keywords: ["hash", "md5", "sha1", "sha256", "摘要", "digest", "checksum", "校验"],
                description: "MD5 / SHA-1 / SHA-256 摘要计算，大小写可选",
                factory: { AnyView(HashCalculatorTool()) }
            ),

        ]
        let formattersTools: [ToolDefinition] = [
            ToolDefinition(
                id: "json-formatter",
                name: "JSON 格式化",
                icon: "curlybraces",
                category: .formatters,
                keywords: ["json", "格式化", "format", "压缩", "minify", "beautify"],
                description: "JSON 格式化与压缩，缩进可选，错误带定位",
                factory: { AnyView(JSONFormatterTool()) }
            ),

            ToolDefinition(
                id: "regex-tester",
                name: "正则测试器",
                icon: "character.cursor.ibeam",
                category: .formatters,
                keywords: ["正则", "regex", "regular", "expression", "匹配", "match"],
                description: "正则表达式匹配测试，支持捕获组与 flags",
                factory: { AnyView(RegexTesterTool()) }
            ),

            ToolDefinition(
                id: "yaml-converter",
                name: "JSON ↔ YAML",
                icon: "arrow.triangle.2.circlepath",
                category: .formatters,
                keywords: ["yaml", "yml", "json", "转换", "convert"],
                description: "JSON 与 YAML 互转（自研最小 YAML 子集）",
                factory: { AnyView(YamlConverterTool()) }
            ),

        ]
        let datetimeTools: [ToolDefinition] = [
            ToolDefinition(
                id: "datetime-converter",
                name: "日期时间转换",
                icon: "calendar.badge.clock",
                category: .datetime,
                keywords: ["时间戳", "timestamp", "日期", "time", "unix", "epoch", "时区"],
                description: "Unix 时间戳与可读日期互转，支持时区切换",
                factory: { AnyView(DateTimeConverterTool()) }
            ),

        ]
        let networkTools: [ToolDefinition] = [
            ToolDefinition(
                id: "url-parser",
                name: "URL 解析器",
                icon: "globe",
                category: .network,
                keywords: ["url", "解析", "parse", "host", "port", "query", "参数"],
                description: "拆解 URL：协议 / 主机 / 端口 / 路径 / 查询参数",
                factory: { AnyView(UrlParserTool()) }
            ),

            ToolDefinition(
                id: "ipv4-subnet",
                name: "IPv4 子网计算",
                icon: "point.3.connected.trianglepath.dotted",
                category: .network,
                keywords: ["ipv4", "子网", "subnet", "cidr", "掩码", "广播", "网络地址"],
                description: "CIDR 子网计算：网络 / 广播 / 掩码 / 可用主机",
                factory: { AnyView(IPv4SubnetTool()) }
            ),

            ToolDefinition(
                id: "http-status",
                name: "HTTP 状态码",
                icon: "list.number",
                category: .network,
                keywords: ["http", "状态码", "status", "404", "500", "错误码"],
                description: "HTTP 状态码速查：1xx-5xx 中英文对照",
                factory: { AnyView(HttpStatusTool()) }
            ),

        ]
        let mathTools: [ToolDefinition] = [
            ToolDefinition(
                id: "percentage",
                name: "百分比计算器",
                icon: "percent",
                category: .math,
                keywords: ["百分比", "percent", "比例", "变化率", "percentage"],
                description: "百分比 / 部分 / 整体 / 变化率计算",
                factory: { AnyView(PercentageTool()) }
            ),

        ]
        let textTools: [ToolDefinition] = [
            ToolDefinition(
                id: "lorem-ipsum",
                name: "Lorem Ipsum 生成器",
                icon: "text.quote",
                category: .text,
                keywords: ["lorem", "ipsum", "占位", "假文", "placeholder", "text"],
                description: "生成 Lorem Ipsum 占位文本，段落数可选",
                factory: { AnyView(LoremIpsumTool()) }
            ),

            ToolDefinition(
                id: "text-statistics",
                name: "文本统计",
                icon: "textformat.123",
                category: .text,
                keywords: ["统计", "stats", "字数", "words", "characters", "lines"],
                description: "统计字符 / 单词 / 行 / 字节数与最频繁词 Top5",
                factory: { AnyView(TextStatisticsTool()) }
            ),

            ToolDefinition(
                id: "text-diff",
                name: "文本对比",
                icon: "rectangle.split.2x1",
                category: .text,
                keywords: ["对比", "diff", "差异", "compare", "lcs", "文本"],
                description: "行级文本差异对比：左右并排，新增/删除行高亮",
                factory: { AnyView(TextDiffTool()) }
            ),

        ]
        let developmentTools: [ToolDefinition] = [
            ToolDefinition(
                id: "chmod",
                name: "CHMOD 权限计算",
                icon: "lock.open",
                category: .development,
                keywords: ["chmod", "权限", "permission", "rwx", "755", "权限位"],
                description: "数字与符号权限互转（755 ↔ rwxr-xr-x）",
                factory: { AnyView(ChmodTool()) }
            ),

        ]
        let rawGroups: [(category: ToolCategory, tools: [ToolDefinition])] = [
            (.converters, convertersTools),
            (.crypto, cryptoTools),
            (.formatters, formattersTools),
            (.text, textTools),
            (.datetime, datetimeTools),
            (.network, networkTools),
            (.math, mathTools),
            (.development, developmentTools),
        ].filter { !$0.tools.isEmpty }

        var seen = Set<String>()
        var duplicateIDs: [String] = []
        var categoryMismatches: [String] = []
        let grouped: [ToolSection] = rawGroups.map { group in
            ToolSection(category: group.category, tools: group.tools.filter { tool in
                // 分类不一致的条目直接丢弃，保证浏览与搜索使用同一分类来源
                guard tool.category == group.category else {
                    categoryMismatches.append("\(tool.id) 声明为 \(tool.category.id) 但放在 \(group.category.id)")
                    return false
                }
                if seen.insert(tool.id).inserted { return true }
                duplicateIDs.append(tool.id)
                return false
            })
        }.filter { !$0.tools.isEmpty }
        if !duplicateIDs.isEmpty {
            let message = "工具 id 重复: \(duplicateIDs.joined(separator: ", "))"
            #if DEBUG
            assertionFailure(message)
            #else
            logger.fault("\(message, privacy: .public)")
            #endif
        }
        if !categoryMismatches.isEmpty {
            let message = "工具分类不一致: \(categoryMismatches.joined(separator: "; "))"
            #if DEBUG
            assertionFailure(message)
            #else
            logger.fault("\(message, privacy: .public)")
            #endif
        }
        return grouped
    }()

    /// 扁平化全部工具（供搜索与导航使用）
    static let allTools: [ToolDefinition] = toolsByCategory.flatMap { $0.tools }

    /// 按 name/id/keywords/description 多词过滤工具（纯数字词按数字边界匹配）；空关键词返回全部
    static func search(_ query: String) -> [ToolSection] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return toolsByCategory }

        let tokens = trimmed.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let matched = allTools.filter { tool in
            let fields = [tool.id, tool.name, tool.description, tool.category.id, tool.category.rawValue] + tool.keywords
            let haystack = fields.joined(separator: " ").lowercased()
            let compactHaystack = haystack.filter { !$0.isWhitespace }
            return tokens.allSatisfy { token in
                if token.allSatisfy(\.isNumber) {
                    return fields.contains { field in
                        field.lowercased().split(whereSeparator: { !$0.isNumber }).contains(Substring(token))
                    }
                }
                if haystack.contains(token) { return true }
                let compactToken = token.filter { !$0.isWhitespace }
                return !compactToken.isEmpty && compactHaystack.contains(compactToken)
            }
        }
        return ToolCategory.allCases.compactMap { category in
            let tools = matched.filter { $0.category == category }
            return tools.isEmpty ? nil : ToolSection(category: category, tools: tools)
        }
    }
}
