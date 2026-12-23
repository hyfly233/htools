//
//  StringExtensions.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 字符串通用扩展（跨工具复用，不依赖 UI 框架）

public extension String {
    /// 空白/换行 + 常见不可见粘贴字符（零宽空格 / BOM）的统一字符集
    private static let blankCharacters: CharacterSet = {
        var set = CharacterSet.whitespacesAndNewlines
        set.insert(charactersIn: "\u{200B}\u{FEFF}")
        return set
    }()

    /// 去除首尾空白、换行及常见不可见粘贴字符（零宽空格 / BOM）
    var trimmed: String {
        trimmingCharacters(in: Self.blankCharacters)
    }

    /// 是否全为空白/不可见字符（不分配新字符串，与 trimmed 共用同一字符集）
    var isBlank: Bool {
        unicodeScalars.allSatisfy { Self.blankCharacters.contains($0) }
    }
}
