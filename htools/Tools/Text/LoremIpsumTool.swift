//
//  LoremIpsumTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - Lorem Ipsum 生成器工具

/// Lorem Ipsum 生成器：段落数可选，一键生成与复制
struct LoremIpsumTool: View {
    private static let defaultParagraphCount = 3
    private static let initialOutput = LoremIpsum.generate(paragraphs: defaultParagraphCount)

    @State private var paragraphCount = Self.defaultParagraphCount
    @State private var output = Self.initialOutput

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("段落数")
                    .foregroundStyle(.secondary)
                Picker("段落数", selection: $paragraphCount) {
                    ForEach(1...8, id: \.self) { Text("\($0)") }
                }
                .labelsHidden()
                .frame(width: 80)

                Spacer()

                Button("重新生成") {
                    generate()
                }
            }

            OutputSection(text: output, label: "生成结果", isPrimaryOutput: true)
                .frame(maxHeight: .infinity)
        }
        .onChange(of: paragraphCount) { _, _ in generate() }
    }

    /// 生成 Lorem 文本
    private func generate() {
        output = LoremIpsum.generate(paragraphs: paragraphCount)
    }
}
