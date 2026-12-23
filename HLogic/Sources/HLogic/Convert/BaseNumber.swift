//
//  BaseNumber.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation

// MARK: - 数字进制转换

/// 数字进制转换工具：支持 2...16 任意进制互转（UInt64 范围内，校验溢出与非法字符）
public enum BaseNumber {
    /// 支持进制的合法字符集
    private static let digits = Array("0123456789ABCDEF")

    /// 转换：`convert("FF", from: 16, to: 10)` → "255"；非法输入返回 nil
    public static func convert(_ input: String, from: Int, to: Int) -> String? {
        guard (2...16).contains(from), (2...16).contains(to) else { return nil }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // 只接受 ASCII 字符，避免 Unicode 全案映射（如 ﬀ → FF）被误当合法数字
        guard trimmed.unicodeScalars.allSatisfy(\.isASCII) else { return nil }

        // 解析为 UInt64（单次遍历，ASCII 校验 + 大小写归并 + 溢出检测）
        var value: UInt64 = 0
        let base = UInt64(from)
        for ch in trimmed.uppercased() {
            guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return nil }
            let code = scalar.value
            let digitValue: UInt64
            switch code {
            case 0x30...0x39: digitValue = UInt64(code - 0x30)
            case 0x41...0x46: digitValue = UInt64(code - 0x41 + 10)
            default: return nil
            }
            guard digitValue < base else { return nil }
            let (multiplied, overflow1) = value.multipliedReportingOverflow(by: base)
            let (added, overflow2) = multiplied.addingReportingOverflow(digitValue)
            guard !overflow1, !overflow2 else { return nil }
            value = added
        }

        // 转目标进制
        guard value != 0 else { return "0" }
        var result = ""
        var v = value
        while v > 0 {
            let remainder = Int(v % UInt64(to))
            result.insert(digits[remainder], at: result.startIndex)
            v /= UInt64(to)
        }
        return result
    }
}
