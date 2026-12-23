//
//  IPv4SubnetTool.swift
//  htools
//
//  Created by fly hy on 8/8/26.
//

import SwiftUI
import HLogic

// MARK: - IPv4 子网计算器工具

/// IPv4 CIDR 子网计算：网络 / 广播 / 掩码 / 可用主机
struct IPv4SubnetTool: View {
    @State private var input = "192.168.1.0/24"
    @State private var result: IPv4Subnet.SubnetResult?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("CIDR")
                    .foregroundStyle(.secondary)
                TextField("a.b.c.d/prefix", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onChange(of: input) { _, _ in calculate() }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let result {
                VStack(alignment: .leading, spacing: 4) {
                    CopyableValueRow(label: "网络地址", value: result.networkAddress)
                    CopyableValueRow(label: "广播地址", value: result.broadcastAddress)
                    CopyableValueRow(label: "子网掩码", value: result.subnetMask)
                    CopyableValueRow(label: "前缀长度", value: "/\(result.prefixLength)")
                    CopyableValueRow(label: "可用主机数", value: "\(result.hostCount)")
                    if result.hostCount > 0 {
                        CopyableValueRow(label: "首主机", value: result.firstHost)
                        CopyableValueRow(label: "末主机", value: result.lastHost)
                    }
                }
                .padding(10)
                .background(CardBackground())
            }

            Spacer()
        }
        .onAppear { calculate() }
    }

    /// 计算；输入尚不含完整前缀（如仍在键入 `192.168.`）时不急着报错
    private func calculate() {
        let trimmed = input.trimmed
        guard !trimmed.isEmpty else {
            result = nil
            errorMessage = nil
            return
        }
        guard let slashIndex = trimmed.firstIndex(of: "/"),
              trimmed.index(after: slashIndex) < trimmed.endIndex else {
            result = nil
            errorMessage = nil
            return
        }
        do {
            result = try IPv4Subnet.calculate(cidr: trimmed)
            errorMessage = nil
        } catch {
            result = nil
            errorMessage = error.localizedDescription
        }
    }
}
