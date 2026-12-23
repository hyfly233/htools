//
//  TextStatistics.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 文本统计

/// 文本统计：字符/单词/行/字节/非空白字符/最频繁词
public struct TextStatistics: Sendable {
    /// 字符数（含换行）
    public let characters: Int
    /// 单词数（空白分隔，含字母/数字的 token；中文等无空格文本按一段计）
    public let words: Int
    /// 行数（空文本算 1 行）
    public let lines: Int
    /// UTF-8 字节数
    public let bytes: Int
    /// 非空白字符数
    public let nonWhitespaceCharacters: Int
    /// 是否因取消回调提前中止（true 时其余字段仅代表已处理前缀）
    public let isPartial: Bool

    /// 最频繁词条目
    public struct WordCount: Equatable, Sendable {
        public let word: String
        public let count: Int

        public init(word: String, count: Int) {
            self.word = word
            self.count = count
        }
    }

    /// 词频表（小写、去首尾标点后计数，供 topWords 直接排序；不同 token 数量有上限）
    private let tokenCounts: [String: Int]
    /// 词频表最多保留的不同 token 数量，避免大文本随机串导致内存无界增长
    public static let maxTrackedTokens = 10_000
    /// 当前词频表实际跟踪的不同 token 数量
    public var trackedTokenCount: Int { tokenCounts.count }

    /// 分析文本；shouldCancel 返回 true 时中止并返回当前已统计结果（供后台任务丢弃）
    public static func analyze(_ text: String, shouldCancel: (() -> Bool)? = nil) -> TextStatistics {
        var bytes = 0
        var characters = 0
        var nonWhitespace = 0
        var newlineCount = 0
        var wordCount = 0
        var tokenCounts: [String: Int] = [:]
        var currentToken: [Character] = []
        currentToken.reserveCapacity(32)
        var currentTokenTruncated = false
        let maxTokenLength = 256

        func finishToken() {
            guard !currentToken.isEmpty else { return }
            var start = 0
            var end = currentToken.count
            while start < end, !(currentToken[start].isLetter || currentToken[start].isNumber) {
                start += 1
            }
            while end > start, !(currentToken[end - 1].isLetter || currentToken[end - 1].isNumber) {
                end -= 1
            }
            if start < end {
                let suffix = currentTokenTruncated ? "…" : ""
                let word = String(currentToken[start..<end]).lowercased() + suffix
                if tokenCounts[word] != nil {
                    tokenCounts[word, default: 0] += 1
                } else {
                    if tokenCounts.count >= Self.maxTrackedTokens {
                        // 超出容量时淘汰低频一半条目，既保持内存有界又给后续高频词留出空间
                        let keep = Self.maxTrackedTokens / 2
                        let sorted = tokenCounts.sorted { lhs, rhs in
                            if lhs.value != rhs.value { return lhs.value > rhs.value }
                            return lhs.key < rhs.key
                        }
                        tokenCounts = Dictionary(uniqueKeysWithValues: sorted.prefix(keep).map { ($0.key, $0.value) })
                    }
                    tokenCounts[word] = 1
                }
                wordCount += 1
            }
            currentToken.removeAll(keepingCapacity: true)
            currentTokenTruncated = false
        }

        var cancelled = false
        for ch in text {
            if characters & 0x3FF == 0, shouldCancel?() == true {
                cancelled = true
                break
            }
            characters += 1
            bytes += ch.utf8.count
            if ch.isNewline {
                newlineCount += 1
            }
            if ch.isWhitespace {
                finishToken()
            } else {
                nonWhitespace += 1
                if currentToken.count < maxTokenLength {
                    currentToken.append(ch)
                } else {
                    currentTokenTruncated = true
                }
            }
        }
        if !cancelled {
            finishToken()
        }
        let lines = text.isEmpty ? 1 : newlineCount + 1
        return TextStatistics(
            characters: characters,
            words: wordCount,
            lines: lines,
            bytes: bytes,
            nonWhitespaceCharacters: nonWhitespace,
            isPartial: cancelled,
            tokenCounts: tokenCounts
        )
    }

    /// 最频繁词 Top N（按出现次数降序，次数相同按字母序）
    public func topWords(limit: Int) -> [WordCount] {
        guard limit > 0 else { return [] }
        var entries: [WordCount] = []
        entries.reserveCapacity(tokenCounts.count)
        for (word, count) in tokenCounts {
            entries.append(WordCount(word: word, count: count))
        }
        entries.sort { lhs, rhs in
            if lhs.count != rhs.count {
                return lhs.count > rhs.count
            }
            return lhs.word < rhs.word
        }
        if entries.count > limit {
            entries = Array(entries.prefix(limit))
        }
        return entries
    }
}
