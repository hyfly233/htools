//
//  SidebarView.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - 侧边栏

/// 侧边栏：置顶分区 + 分类分组 + 工具列表 + 搜索框
///
/// 只消费工具元数据（name/icon），绝不调用 factory —— 未选中的工具视图不实例化（M2）。
struct SidebarView: View {
    @Environment(AppState.self) private var appState
    /// 搜索框焦点：用于 ⌘F 把光标送进搜索框（`.searchable` 本身不占 ⌘F）
    @FocusState private var searchFieldFocused: Bool

    var body: some View {
        @Bindable var appState = appState
        // 搜索过滤行时 List 可能回写 nil；只接受实际选中的工具，避免清空当前页面状态
        let selection = Binding<ToolDefinition?>(
            get: { appState.selectedTool },
            set: { newValue in
                if let tool = newValue, appState.selectedTool != tool {
                    appState.selectedTool = tool
                }
            }
        )

        List(selection: selection) {
            // 搜索时打平展示全部命中项；无搜索词时按置顶 + 分类分组
            if appState.searchText.isBlank {
                // 置顶分区（仅当有置顶工具时显示）
                let pinned = pinnedTools
                if !pinned.isEmpty {
                    Section {
                        ForEach(pinned) { tool in
                            ToolRow(tool: tool)
                        }
                    } header: {
                        Label("置顶", systemImage: "pin")
                    }
                }
                // 分类分组（排除已置顶的工具，避免重复展示）
                ForEach(nonPinnedCategories) { section in
                    Section {
                        ForEach(section.tools) { tool in
                            ToolRow(tool: tool)
                        }
                    } header: {
                        Label(section.category.rawValue, systemImage: section.category.icon)
                    }
                }
            } else {
                let results = ToolRegistry.search(appState.searchText)
                if results.isEmpty {
                    Section {
                        Text("没有匹配的工具")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(results) { section in
                        Section {
                            ForEach(section.tools) { tool in
                                ToolRow(tool: tool)
                            }
                        } header: {
                            Label(section.category.rawValue, systemImage: section.category.icon)
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("htools")
        .searchable(text: $appState.searchText, placement: .sidebar, prompt: "搜索工具…")
        .searchFocused($searchFieldFocused)
        // ⌘F 聚焦搜索框：放在 background 里的隐藏按钮才拿得到快捷键（.searchable 自己不注册 ⌘F）
        .background {
            Button("搜索") { searchFieldFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .frame(width: 0, height: 0)
                .focusable(false)
                .accessibilityHidden(true)
        }
    }

    /// 已置顶的工具（按置顶顺序）
    private var pinnedTools: [ToolDefinition] {
        appState.pinnedToolIDs.compactMap { id in
            ToolRegistry.allTools.first { $0.id == id }
        }
    }

    /// 排除置顶工具后的分类分组
    private var nonPinnedCategories: [ToolSection] {
        ToolRegistry.toolsByCategory.map { section in
            ToolSection(category: section.category, tools: section.tools.filter { !appState.isPinned($0) })
        }
        .filter { !$0.tools.isEmpty }
    }
}

// MARK: - 工具行

/// 侧边栏单行：图标 + 名称 + 置顶按钮（元数据渲染，零工厂调用）
private struct ToolRow: View {
    let tool: ToolDefinition
    @Environment(AppState.self) private var appState
    @State private var isHovering = false
    @FocusState private var pinFocused: Bool

    private var showPinButton: Bool {
        appState.isPinned(tool) || isHovering || pinFocused
    }

    var body: some View {
        HStack(spacing: 4) {
            Label {
                Text(tool.name)
            } icon: {
                Image(systemName: tool.icon)
                    .frame(width: 20)
            }
            Spacer()
            // 置顶按钮：只在悬停或已置顶时出现。
            // 常驻会让 22 行各长出一个小图标，视觉噪音盖过工具名本身。
            Button {
                appState.togglePin(tool)
            } label: {
                Image(systemName: appState.isPinned(tool) ? "pin.fill" : "pin")
                    .foregroundStyle(appState.isPinned(tool) ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.borderless)
            .help(appState.isPinned(tool) ? "取消置顶" : "置顶")
            .focused($pinFocused)
            .opacity(showPinButton ? 1 : 0)
            .allowsHitTesting(showPinButton)
            .accessibilityLabel(appState.isPinned(tool) ? "取消置顶 \(tool.name)" : "置顶 \(tool.name)")
        }
        .tag(tool)
        .contextMenu {
            Button(appState.isPinned(tool) ? "取消置顶" : "置顶") {
                appState.togglePin(tool)
            }
        }
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
    }
}
