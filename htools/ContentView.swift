//
//  ContentView.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI

// MARK: - 主界面

/// 应用主界面：三栏式布局
///
/// - sidebar：工具分类与列表（SidebarView）
/// - detail：NavigationStack，选中工具时直接通过 `if let` 渲染 ToolHostView（M2）
struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } detail: {
            NavigationStack {
                if let tool = appState.selectedTool {
                    ToolHostView(tool: tool)
                        .id(tool.id)
                } else {
                    ToolEmptyPlaceholder()
                }
            }
        }
        .frame(minWidth: 860, minHeight: 560)
    }
}

#Preview {
    ContentView()
        .environment(AppState())
}
