//
//  UUIDGeneratorTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - UUID 生成器工具

/// UUID v4 生成器：批量生成 + 大小写切换 + 一键复制
struct UUIDGeneratorTool: View {
    /// 批量数量选项
    private static let countOptions = [1, 5, 10, 20]

    @State private var count = 5
    @State private var uppercase = false
    @State private var uuids: [String] = []
    @State private var copyFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 控制区
            HStack {
                Text("数量")
                    .foregroundStyle(.secondary)
                Picker("数量", selection: $count) {
                    ForEach(Self.countOptions, id: \.self) { Text("\($0) 个") }
                }
                .labelsHidden()
                .frame(width: 90)

                Toggle("大写", isOn: $uppercase)
                    .toggleStyle(.checkbox)

                Spacer()

                Button("重新生成") {
                    generate()
                }
            }

            // UUID 列表：卡片高度跟随行数（ScrollView 是贪婪容器，maxHeight 不会让它收缩，
            // 必须按行数算一个确定高度，否则 5 行内容配一屏高的空卡片）
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(uuids, id: \.self) { uuid in
                        CopyableValueRow(label: "", value: uuid)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(CGFloat(uuids.count) * 25 + 16, 180))
            .background(CardBackground())

            // 全选复制
            HStack {
                Button {
                    copyFailed = !copyToPasteboard(uuids.joined(separator: "\n"))
                } label: {
                    Label("复制全部", systemImage: "doc.on.doc")
                }
                .disabled(uuids.isEmpty)
                if copyFailed {
                    Text("复制失败：无法写入剪贴板")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
            }

            Spacer()
        }
        .onAppear { generate() }
        .onChange(of: count) { _, _ in generate() }
        .onChange(of: uppercase) { _, isUppercase in
            // 切换大小写只重映射现有值，不重新生成
            uuids = uuids.map { isUppercase ? $0.uppercased() : $0.lowercased() }
        }
    }

    /// 生成 UUID 列表
    private func generate() {
        let generated = UUIDGenerator.generateV4(count: count)
        uuids = generated.map { uppercase ? $0.uppercased() : $0 }
    }
}
