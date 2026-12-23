//
//  HttpStatusTool.swift
//  htools
//
//  Created by fly hy on 8/8/26.
//

import SwiftUI
import HLogic

// MARK: - HTTP 状态码速查工具

/// HTTP 状态码速查：搜索 + 分类分组
struct HttpStatusTool: View {
    @State private var searchText = ""

    /// 过滤后的条目
    private var filteredEntries: [HttpStatus.Entry] {
        let trimmed = searchText.trimmed
        guard !trimmed.isEmpty else { return HttpStatus.allEntries }
        let lowerNeedle = trimmed.lowercased()
        return HttpStatus.allEntries.filter { entry in
            "\(entry.code)".contains(trimmed)
                || entry.phrase.lowercased().contains(lowerNeedle)
                || entry.chinese.contains(trimmed)
        }
    }

    /// 按分类分组（包含未归属固定分类的兜底组）
    private func groups(for entries: [HttpStatus.Entry]) -> [(title: String, entries: [HttpStatus.Entry])] {
        var result: [(title: String, entries: [HttpStatus.Entry])] = []
        for category in HttpStatus.Category.allCases {
            let list = entries.filter { $0.category == category }
            if !list.isEmpty {
                result.append((category.rawValue, list))
            }
        }
        let others = entries.filter { $0.category == nil }
        if !others.isEmpty {
            result.append(("其他", others))
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("搜索状态码 / 短语 / 中文（如 404、not found、未认证）", text: $searchText)
                .textFieldStyle(.roundedBorder)

            let entries = filteredEntries
            if entries.isEmpty {
                ContentUnavailableView(
                    "未找到匹配的状态码",
                    systemImage: "magnifyingglass",
                    description: Text("尝试其他关键词，如 404、not found 或 未认证")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(groups(for: entries), id: \.title) { group in
                        Section(group.title) {
                            ForEach(group.entries, id: \.code) { entry in
                                HStack {
                                    Text("\(entry.code)")
                                        .font(.system(.body, design: .monospaced).bold())
                                        .frame(width: 48, alignment: .trailing)
                                    Text(entry.phrase)
                                        .frame(width: 220, alignment: .leading)
                                    Text(entry.chinese)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                }
                                .padding(.vertical, 1)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}
