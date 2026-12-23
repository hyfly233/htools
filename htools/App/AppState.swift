//
//  AppState.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI

// MARK: - 全局应用状态

/// 全局应用状态：当前选中工具 + 搜索词 + 置顶工具
///
/// 用 `@Observable`（M5）替代 ObservableObject —— 零 Combine 开销，状态更新更轻。
/// 侧边栏与详情区共享此状态。
@MainActor
@Observable
final class AppState {
    /// 当前选中的工具（nil 表示未选择，详情区显示占位）
    var selectedTool: ToolDefinition?

    /// 搜索关键词（侧边栏 .searchable 双向绑定）
    var searchText: String = ""

    /// 置顶工具 id 集合（顺序保持置顶先后；保留当前版本暂不存在的 id）
    private(set) var pinnedToolIDs: [String]
    private let defaults: UserDefaults

    /// UserDefaults 持久化键
    private static let pinnedKey = "pinnedToolIDs"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.stringArray(forKey: Self.pinnedKey) ?? []
        var seen = Set<String>()
        let deduped = stored.filter { seen.insert($0).inserted }
        pinnedToolIDs = deduped
        if deduped != stored {
            defaults.set(deduped, forKey: Self.pinnedKey)
        }
    }

    // MARK: 置顶

    /// 是否已置顶
    func isPinned(_ tool: ToolDefinition) -> Bool {
        pinnedToolIDs.contains(tool.id)
    }

    /// 切换置顶状态（新置顶的排在最前），并持久化
    func togglePin(_ tool: ToolDefinition) {
        if pinnedToolIDs.contains(tool.id) {
            pinnedToolIDs.removeAll { $0 == tool.id }
        } else {
            pinnedToolIDs.insert(tool.id, at: 0)
        }
        defaults.set(pinnedToolIDs, forKey: Self.pinnedKey)
    }
}
