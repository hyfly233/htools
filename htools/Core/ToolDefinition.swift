//
//  ToolDefinition.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI

// MARK: - 工具分类（侧边栏分组依据，对标 DevToys / it-tools 的分类体系）

/// 工具分类枚举：决定侧边栏分组顺序与图标
enum ToolCategory: String, CaseIterable, Identifiable, Hashable {
    /// 转换器：编解码、进制等
    case converters = "转换器"
    /// 加密与哈希：摘要、校验、生成器
    case crypto = "加密 / 哈希"
    /// 格式化：JSON 美化等
    case formatters = "格式化"
    /// 文本工具：统计、Lorem、正则
    case text = "文本"
    /// 日期时间
    case datetime = "日期时间"
    /// 网络：URL、IP、HTTP
    case network = "网络"
    /// 数学：百分比
    case math = "数学"
    /// 开发：权限等
    case development = "开发"

    var id: String {
        switch self {
        case .converters: "converters"
        case .crypto: "crypto"
        case .formatters: "formatters"
        case .text: "text"
        case .datetime: "datetime"
        case .network: "network"
        case .math: "math"
        case .development: "development"
        }
    }

    /// 分类对应的 SF Symbol 图标名
    var icon: String {
        switch self {
        case .converters: "arrow.left.arrow.right"
        case .crypto: "lock.shield"
        case .formatters: "text.alignleft"
        case .text: "textformat"
        case .datetime: "calendar"
        case .network: "network"
        case .math: "function"
        case .development: "hammer"
        }
    }
}

// MARK: - 工具定义

/// 工具元数据 + 懒加载工厂
///
/// 对标 it-tools 的 `Tool` 模型（name/path/description/keywords/component 懒加载）。
/// `factory` 闭包只在工具被选中时调用，未选中的工具视图不实例化 —— 这是内存极低的核心机制（M2）。
struct ToolDefinition: Identifiable, Hashable {
    /// 唯一标识，如 "base64"
    let id: String
    /// 中文显示名
    let name: String
    /// SF Symbol 图标名（ToolRegistry.allTools 在 DEBUG 下用 NSImage(systemSymbolName:) 校验）
    let icon: String
    /// 所属分类
    let category: ToolCategory
    /// 搜索关键词（中英混合，供 .searchable 过滤）
    let keywords: [String]
    /// 一句中文描述
    let description: String
    /// 懒加载工厂：选中时才创建工具视图（M2）
    let factory: @MainActor () -> AnyView

    init(
        id: String,
        name: String,
        icon: String,
        category: ToolCategory,
        keywords: [String],
        description: String,
        factory: @escaping @MainActor () -> AnyView
    ) {
        self.id = id
        self.name = name
        if NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil {
            self.icon = icon
        } else {
            let message = "无效 SF Symbol: \(icon)（工具 \(id)）"
            #if DEBUG
            assertionFailure(message)
            #else
            NSLog("%@", message)
            #endif
            self.icon = "wrench.and.screwdriver"
        }
        self.category = category
        self.keywords = keywords
        self.description = description
        self.factory = factory
    }

    // MARK: Hashable（factory 闭包无法比较，仅按 id 参与哈希）

    static func == (lhs: ToolDefinition, rhs: ToolDefinition) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
