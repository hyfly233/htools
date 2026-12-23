//
//  ToolHostView.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI

// MARK: - 工具容器

/// 工具通用容器：标题 + 描述 + 工具内容
///
/// 这是懒加载的入口（M2）：`tool.factory()` 在此才被调用，
/// 离开该工具时整个视图（含其 @State）随导航销毁，内存回归基线。
struct ToolHostView: View {
    let tool: ToolDefinition

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 标题区：图标 + 名称 + 描述是**唯一**的一处标题。
            // 不要再加 .navigationTitle(tool.name) —— 窗口标题栏与这里会显示同一个名字（重复）。
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: tool.icon)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(tool.name)
                    .font(.title3.bold())
                    .layoutPriority(1)
                Text(tool.description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(tool.description)
                Spacer(minLength: 0)
            }

            Divider()

            // 工具内容（懒加载工厂调用点）
            tool.factory()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
        // 必须显式撑满：NavigationStack 中内容视图无 maxWidth 时不拉伸（SwiftUI 布局坑）
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(minWidth: 520, minHeight: 380)
    }
}

// MARK: - 空状态占位

/// 未选中工具时的详情区占位
struct ToolEmptyPlaceholder: View {
    var body: some View {
        ContentUnavailableView(
            "选择一个工具",
            systemImage: "wrench.and.screwdriver",
            description: Text("从左侧列表选择一个工具开始使用")
        )
    }
}
