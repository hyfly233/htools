//
//  RegexTester.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 正则匹配测试

/// 正则匹配测试：NSRegularExpression 封装（匹配列表 + 捕获组）
public enum RegexTester {
    /// 单次查找最多返回的匹配数（避免极端输入耗尽内存）
    public static let defaultMaxMatches = 5_000
    /// 允许的最大正则模式长度
    public static let maxPatternLength = 10_000
    /// 允许的最大输入长度（UTF-8 字节）
    public static let maxInputLength = 1_000_000
    /// 单条匹配最多提取的捕获组数
    public static let maxCaptureGroupsPerMatch = 100
    /// 单次 search 累计捕获文本字符预算
    public static let maxCapturedCharacters = 200_000
    /// 单次 search 累计匹配文本字符预算
    public static let maxTotalMatchCharacters = 2_000_000

    /// 单条匹配结果
    public struct Match: Equatable, Sendable {
        /// 完整匹配文本
        public let text: String
        /// 捕获组内容（不含整体，空组为 nil）
        public let groups: [String?]

        public init(text: String, groups: [String?]) {
            self.text = text
            self.groups = groups
        }
    }

    /// 单次查找结果（含是否因达到上限被截断）
    public struct SearchResult: Equatable, Sendable {
        public let matches: [Match]
        public let truncated: Bool
        /// 是否因 shouldCancel 提前中止（matches 可能只是前缀）
        public let cancelled: Bool

        public init(matches: [Match], truncated: Bool, cancelled: Bool = false) {
            self.matches = matches
            self.truncated = truncated
            self.cancelled = cancelled
        }
    }

    /// 错误类型
    public enum RegexError: LocalizedError {
        case invalidPattern(String)
        case patternTooLong(Int)
        case inputTooLong(Int)

        public var errorDescription: String? {
            switch self {
            case .invalidPattern(let detail):
                return "正则语法错误：\(detail)"
            case .patternTooLong(let limit):
                return "正则表达式过长（最多 \(limit) 字符）"
            case .inputTooLong(let limit):
                return "输入文本过长（最多 \(limit) 字节），请分段测试"
            }
        }
    }

    /// 查找全部匹配（最多 defaultMaxMatches 条）；maxMatches <= 0 返回空
    public static func findMatches(
        pattern: String,
        in text: String,
        caseInsensitive: Bool = false,
        multiline: Bool = false,
        maxMatches: Int = defaultMaxMatches,
        shouldCancel: (() -> Bool)? = nil
    ) throws -> [Match] {
        try search(
            pattern: pattern,
            in: text,
            caseInsensitive: caseInsensitive,
            multiline: multiline,
            maxMatches: maxMatches,
            shouldCancel: shouldCancel
        ).matches
    }

    /// 查找匹配并返回是否被 maxMatches 上限截断；shouldCancel 在每次匹配回调之间检查
    ///
    /// - Important: 仍不提供硬性单次匹配超时；`.reportProgress` 让长匹配期间可周期性响应
    ///   `shouldCancel`，但对极度灾难性回溯仍建议限制输入规模并避免不可信正则。
    public static func search(
        pattern: String,
        in text: String,
        caseInsensitive: Bool = false,
        multiline: Bool = false,
        maxMatches: Int = defaultMaxMatches,
        shouldCancel: (() -> Bool)? = nil
    ) throws -> SearchResult {
        guard pattern.count <= maxPatternLength else {
            throw RegexError.patternTooLong(maxPatternLength)
        }
        guard text.utf8.count <= maxInputLength else {
            throw RegexError.inputTooLong(maxInputLength)
        }
        var options: NSRegularExpression.Options = []
        if caseInsensitive { options.insert(.caseInsensitive) }
        if multiline { options.insert(.anchorsMatchLines) }

        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            let nsError = error as NSError
            let raw = nsError.localizedFailureReason ?? error.localizedDescription
            let brief = raw.count > 100 ? String(raw.prefix(100)) + "…" : raw
            throw RegexError.invalidPattern("模式语法无效，请检查括号/量词/转义（\(brief)）")
        }

        // 关键：NSRange 的长度单位是 UTF-16 code unit（NSString length），
        // 不是 UTF-8 字节数 —— 含中文/emoji 时两者不等，传错会越界崩溃（NSRangeException）
        guard maxMatches > 0 else { return SearchResult(matches: [], truncated: false) }
        if shouldCancel?() == true { return SearchResult(matches: [], truncated: false, cancelled: true) }

        let nsText = text as NSString
        let range = NSRange(location: 0, length: nsText.length)
        var results: [Match] = []
        results.reserveCapacity(min(maxMatches, 64))
        var truncated = false
        var cancelled = false
        var totalMatchCharacters = 0
        var totalCapturedCharacters = 0

        // .reportProgress 会让回调在长匹配过程中以 result == nil 周期性触发，可及时检查取消
        regex.enumerateMatches(in: text, options: [.reportProgress], range: range) { result, _, stop in
            if shouldCancel?() == true {
                cancelled = true
                stop.pointee = true
                return
            }
            guard let result else { return }
            if results.count >= maxMatches {
                truncated = true
                stop.pointee = true
                return
            }
            let fullRange = result.range
            if totalMatchCharacters + fullRange.length > maxTotalMatchCharacters {
                truncated = true
                stop.pointee = true
                return
            }
            let fullText = nsText.substring(with: fullRange)
            totalMatchCharacters += fullText.count

            var groups: [String?] = []
            let groupCount = min(result.numberOfRanges - 1, maxCaptureGroupsPerMatch)
            if result.numberOfRanges - 1 > maxCaptureGroupsPerMatch {
                truncated = true
            }
            if groupCount > 0 {
                groups.reserveCapacity(groupCount)
                for idx in 1...groupCount {
                    let r = result.range(at: idx)
                    guard r.location != NSNotFound else {
                        groups.append(nil)
                        continue
                    }
                    if totalCapturedCharacters + r.length > maxCapturedCharacters {
                        truncated = true
                        break
                    }
                    let groupText = nsText.substring(with: r)
                    totalCapturedCharacters += groupText.count
                    groups.append(groupText)
                }
            }
            results.append(Match(text: fullText, groups: groups))
        }
        return SearchResult(matches: results, truncated: truncated, cancelled: cancelled)
    }
}
