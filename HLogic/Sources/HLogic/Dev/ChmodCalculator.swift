//
//  ChmodCalculator.swift
//  HLogic
//
//  Created by fly hy on 8/8/26.
//

import Foundation

// MARK: - CHMOD 权限计算

/// CHMOD 权限计算：数字模式（755）↔ 符号模式（rwxr-xr-x）
public enum ChmodCalculator {
    /// 解析错误
    public enum ParseError: LocalizedError {
        case invalidNumeric
        case invalidSymbolic

        public var errorDescription: String? {
            switch self {
            case .invalidNumeric:
                return "数字权限必须是 000...777 的三位八进制"
            case .invalidSymbolic:
                return "符号权限必须形如 rwxr-xr-x（9 位）"
            }
        }
    }

    /// 数字 → 符号（如 755 → rwxr-xr-x）
    public static func toSymbolic(_ numeric: Int) throws -> String {
        guard (0...777).contains(numeric) else { throw ParseError.invalidNumeric }
        let digits = [numeric / 100, (numeric / 10) % 10, numeric % 10]
        guard digits.allSatisfy({ (0...7).contains($0) }) else { throw ParseError.invalidNumeric }
        return digits.map { digitToSymbols($0) }.joined()
    }

    /// 符号 → 数字（如 rwxr-xr-x → 755）
    public static func toNumeric(_ symbolic: String) throws -> Int {
        let trimmed = symbolic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 9 else { throw ParseError.invalidSymbolic }

        var result = 0
        for group in 0..<3 {
            let start = trimmed.index(trimmed.startIndex, offsetBy: group * 3)
            let end = trimmed.index(start, offsetBy: 3)
            let groupString = String(trimmed[start..<end])
            guard let digit = symbolsToDigit(groupString) else {
                throw ParseError.invalidSymbolic
            }
            result = result * 10 + digit
        }
        return result
    }

    /// 单组数字 → 符号（如 7 → rwx）
    private static func digitToSymbols(_ digit: Int) -> String {
        let read = digit & 4 != 0 ? "r" : "-"
        let write = digit & 2 != 0 ? "w" : "-"
        let exec = digit & 1 != 0 ? "x" : "-"
        return read + write + exec
    }

    /// 单组符号 → 数字（如 rwx → 7）
    private static func symbolsToDigit(_ symbols: String) -> Int? {
        guard symbols.count == 3 else { return nil }
        var value = 0
        let chars = Array(symbols)
        // r w x 顺序
        let read = chars[0], write = chars[1], exec = chars[2]
        guard read == "r" || read == "-" else { return nil }
        guard write == "w" || write == "-" else { return nil }
        guard exec == "x" || exec == "-" else { return nil }
        if read == "r" { value += 4 }
        if write == "w" { value += 2 }
        if exec == "x" { value += 1 }
        return value
    }
}
