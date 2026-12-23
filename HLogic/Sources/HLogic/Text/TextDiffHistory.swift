//
//  TextDiffHistory.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 文本对比历史记录

/// 单条文本对比历史记录
public struct TextDiffHistoryEntry: Codable, Equatable, Identifiable, Sendable {
    /// 记录唯一标识
    public let id: UUID
    /// 用户自定义名称（空时展示预览兜底）
    public var name: String
    /// 对比原文
    public let oldText: String
    /// 对比新文
    public let newText: String
    /// 保存时间
    public let createdAt: Date

    public init(id: UUID = UUID(), name: String = "", oldText: String, newText: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.oldText = oldText
        self.newText = newText
        self.createdAt = createdAt
    }

    /// 列表展示名称：优先用户命名，未命名时用"原文预览 → 新文预览"
    public var displayName: String {
        let trimmed = name.trimmed
        guard trimmed.isEmpty else { return trimmed }
        return "\(oldPreview) → \(newPreview)"
    }

    /// 原文首行预览（空文本显示占位）
    public var oldPreview: String { Self.preview(oldText) }

    /// 新文首行预览（空文本显示占位）
    public var newPreview: String { Self.preview(newText) }

    /// 有界扫描首个换行前最多 60 个字符，避免对超大单行文本整段 trim/拷贝
    private static func preview(_ text: String) -> String {
        guard !text.isEmpty else { return "（空）" }
        var collected: [Character] = []
        collected.reserveCapacity(64)
        var started = false
        var truncated = false
        var sawNewline = false
        var skippedWhitespace = 0
        var whitespaceCapHit = false
        for ch in text {
            if ch.isNewline {
                sawNewline = true
                break
            }
            if !started {
                if ch.isWhitespace {
                    skippedWhitespace += 1
                    if skippedWhitespace >= 60 {
                        whitespaceCapHit = true
                        break
                    }
                    continue
                }
                started = true
            }
            if collected.count < 60 {
                collected.append(ch)
            } else {
                truncated = true
                break
            }
        }
        if whitespaceCapHit {
            return "…"
        }
        while let last = collected.last, last.isWhitespace {
            collected.removeLast()
        }
        if collected.isEmpty {
            return sawNewline ? "（空行）" : "（空）"
        }
        return String(collected) + (truncated ? "…" : "")
    }

    // MARK: Codable 兼容旧数据

    private enum CodingKeys: String, CodingKey {
        case id, name, oldText, newText, createdAt
    }

    /// 旧版本记录没有 name 字段，缺失时按空字符串处理
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        oldText = try container.decode(String.self, forKey: .oldText)
        newText = try container.decode(String.self, forKey: .newText)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(oldText, forKey: .oldText)
        try container.encode(newText, forKey: .newText)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

/// 文本对比历史记录管理（纯逻辑，不含持久化存储）
public enum TextDiffHistory {
    /// 最多保留的历史条数
    public static let maxEntries = 50

    /// 记录一次对比：去重后置顶，超过上限截断；两侧都为空白时忽略
    ///
    /// 相同内容再次记录时保留原 `id` 与 `createdAt`；仅在传入非空名称时更新名称。
    public static func recorded(
        oldText: String,
        newText: String,
        name: String = "",
        into entries: [TextDiffHistoryEntry],
        at date: Date = Date()
    ) -> [TextDiffHistoryEntry] {
        guard !(oldText.isBlank && newText.isBlank) else { return entries }
        let trimmedName = name.trimmed
        if let existingIndex = entries.firstIndex(where: { $0.oldText == oldText && $0.newText == newText }) {
            var updated = entries
            var existing = updated.remove(at: existingIndex)
            if !trimmedName.isEmpty {
                existing.name = trimmedName
            }
            updated.insert(existing, at: 0)
            if updated.count > maxEntries {
                updated.removeLast(updated.count - maxEntries)
            }
            return updated
        }
        var updated = entries
        updated.insert(
            TextDiffHistoryEntry(name: trimmedName, oldText: oldText, newText: newText, createdAt: date),
            at: 0
        )
        if updated.count > maxEntries {
            updated.removeLast(updated.count - maxEntries)
        }
        return updated
    }

    /// 重命名指定历史记录
    public static func renamed(id: UUID, name: String, in entries: [TextDiffHistoryEntry]) -> [TextDiffHistoryEntry] {
        let trimmed = name.trimmed
        return entries.map { entry in
            guard entry.id == id else { return entry }
            var updated = entry
            updated.name = trimmed
            return updated
        }
    }

    /// 删除指定历史记录
    public static func removing(id: UUID, from entries: [TextDiffHistoryEntry]) -> [TextDiffHistoryEntry] {
        entries.filter { $0.id != id }
    }

    /// 编码历史记录为 JSON 数据
    public static func encode(_ entries: [TextDiffHistoryEntry]) -> Data? {
        try? JSONEncoder().encode(entries)
    }

    /// 单元素解码容器：失败时返回 nil 而不使整个数组解码失败
    private struct LossyEntry: Decodable {
        let value: TextDiffHistoryEntry?

        init(from decoder: Decoder) throws {
            value = try? TextDiffHistoryEntry(from: decoder)
        }
    }

    /// 解码结果（含是否存在损坏条目）
    public struct DecodeResult: Sendable {
        public let entries: [TextDiffHistoryEntry]
        public let hadCorruptEntries: Bool
    }

    /// 单次 JSONDecoder 解码历史记录，返回去重/截断后的条目及损坏标记
    public static func decodeResult(_ data: Data?) -> DecodeResult {
        guard let data,
              let decoded = try? JSONDecoder().decode([LossyEntry].self, from: data) else {
            return DecodeResult(entries: [], hadCorruptEntries: data != nil)
        }
        var hadCorrupt = false
        var seenIDs = Set<UUID>()
        var result: [TextDiffHistoryEntry] = []
        for item in decoded {
            guard let entry = item.value else {
                hadCorrupt = true
                continue
            }
            guard seenIDs.insert(entry.id).inserted else { continue }
            if result.count < maxEntries {
                result.append(entry)
            }
            // 不在达到上限后提前退出：尾部损坏元素仍需被扫描并标记，供调用方修复文件
        }
        return DecodeResult(entries: result, hadCorruptEntries: hadCorrupt)
    }

    /// 单次 JSONDecoder 解码历史记录；单条损坏只跳过该条，整体非法返回空数组
    public static func decode(_ data: Data?) -> [TextDiffHistoryEntry] {
        decodeResult(data).entries
    }
}
