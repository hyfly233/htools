//
//  DateTimeConverterTool.swift
//  htools
//
//  Created by fly hy on 8/4/26.
//

import SwiftUI
import HLogic

// MARK: - 日期时间转换工具

/// Unix 时间戳 ↔ 可读格式互转，时区可选
struct DateTimeConverterTool: View {
    /// 常用时区选项
    private static let timeZones = ["UTC", "Asia/Shanghai", "Asia/Tokyo", "America/New_York", "Europe/London", "本地"]

    @State private var timestampInput = ""
    @State private var dateInput = ""
    @State private var timeZone = "UTC"
    @State private var timestampResult = ""
    @State private var dateResult = ""
    @State private var timestampError: String?
    @State private var dateError: String?
    @State private var convertedTimestampInput = ""
    @State private var convertedDateInput = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 时区选择
            HStack {
                Text("时区")
                    .foregroundStyle(.secondary)
                Picker("时区", selection: $timeZone) {
                    ForEach(Self.timeZones, id: \.self) { Text($0) }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

                Button("当前时间") {
                    timestampInput = String(Int(DateTimeConverter.now()))
                    convertTimestamp()
                }
            }

            Divider()

            // 时间戳 → 日期
            VStack(alignment: .leading, spacing: 8) {
                Text("时间戳 → 日期时间")
                    .font(.headline)
                HStack {
                    TextField("Unix 时间戳（秒）", text: $timestampInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onSubmit { convertTimestamp() }
                        .onChange(of: timestampInput) { _, newValue in
                            if newValue != convertedTimestampInput {
                                timestampResult = ""
                                timestampError = nil
                            }
                        }
                    Button("转换") { convertTimestamp() }
                }
                if let timestampError {
                    Text(timestampError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                OutputSection(text: timestampResult, label: "结果", emptyHint: "输入时间戳后点击转换", isPrimaryOutput: true)
                    .frame(minHeight: 60)
            }

            Divider()

            // 日期 → 时间戳
            VStack(alignment: .leading, spacing: 8) {
                Text("日期时间 → 时间戳")
                    .font(.headline)
                HStack {
                    TextField("yyyy-MM-dd HH:mm:ss", text: $dateInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onSubmit { convertDate() }
                        .onChange(of: dateInput) { _, newValue in
                            if newValue != convertedDateInput {
                                dateResult = ""
                                dateError = nil
                            }
                        }
                    Button("转换") { convertDate() }
                }
                if let dateError {
                    Text(dateError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                OutputSection(text: dateResult, label: "结果", emptyHint: "输入日期后点击转换", isPrimaryOutput: false)
                    .frame(minHeight: 60)
            }

            Spacer()
        }
        .onAppear {
            // 默认展示当前时间戳
            if timestampInput.isEmpty {
                timestampInput = String(Int(DateTimeConverter.now()))
                convertTimestamp()
            }
        }
        .onChange(of: timeZone) { _, _ in
            if timestampInput == convertedTimestampInput {
                convertTimestamp()
            }
            if dateInput == convertedDateInput {
                convertDate()
            }
        }
    }

    /// 时间戳 → 日期
    private func convertTimestamp() {
        convertedTimestampInput = timestampInput
        guard !timestampInput.trimmed.isEmpty else {
            timestampResult = ""
            timestampError = nil
            return
        }
        guard let seconds = Int64(timestampInput.trimmed) else {
            timestampResult = ""
            timestampError = "时间戳必须是整数秒"
            return
        }
        do {
            timestampResult = try DateTimeConverter.format(timestamp: TimeInterval(seconds), timeZone: timeZone)
            timestampError = nil
        } catch {
            timestampResult = ""
            timestampError = error.localizedDescription
        }
    }

    /// 日期 → 时间戳
    private func convertDate() {
        convertedDateInput = dateInput
        guard !dateInput.trimmed.isEmpty else {
            dateResult = ""
            dateError = nil
            return
        }
        do {
            let ts = try DateTimeConverter.timestamp(from: dateInput.trimmed, timeZone: timeZone)
            dateResult = String(Int(ts))
            dateError = nil
        } catch {
            dateResult = ""
            dateError = error.localizedDescription
        }
    }
}
