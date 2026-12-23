//
//  PasswordGenerator.swift
//  HLogic
//
//  Created by fly hy on 8/5/26.
//

import Foundation
import CryptoKit

// MARK: - 密码生成器

/// 安全密码生成 + 强度分析（熵计算）
///
/// 随机源：CryptoKit HMAC-SHA256 计数器 DRBG 生成连续字节流，
/// 每个字符用拒绝采样从字节流取均匀分布的值，不做 32 字节循环复用。
public enum PasswordGenerator {
    /// 字符集选项（位掩码组合）
    public struct Option: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// 小写字母 a-z
        public static let lowercase = Option(rawValue: 1 << 0)
        /// 大写字母 A-Z
        public static let uppercase = Option(rawValue: 1 << 1)
        /// 数字 0-9
        public static let digits = Option(rawValue: 1 << 2)
        /// 常见符号
        public static let symbols = Option(rawValue: 1 << 3)
    }

    /// 强度等级
    public enum Strength: String {
        case weak = "弱"
        case medium = "中"
        case strong = "强"
    }

    /// 生成错误
    public enum GenerateError: LocalizedError {
        case invalidLength
        case lengthTooShort(required: Int)
        case emptyCharset

        public var errorDescription: String? {
            switch self {
            case .invalidLength:
                return "密码长度必须为正整数"
            case .lengthTooShort(let required):
                return "密码长度至少需要 \(required) 位才能包含所有选中的字符集"
            case .emptyCharset:
                return "至少选择一个字符集"
            }
        }
    }

    /// 符号字符集（避免歧义字符）
    private static let symbolSet = "!@#$%^&*()-_=+[]{};:,.<>?"
    private static let lowercaseSet = "abcdefghijklmnopqrstuvwxyz"
    private static let uppercaseSet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    private static let digitsSet = "0123456789"

    /// 生成随机密码
    public static func generate(length: Int, options: Option) throws -> String {
        guard length > 0 else { throw GenerateError.invalidLength }

        let charset = charset(for: options)
        guard !charset.isEmpty else { throw GenerateError.emptyCharset }

        let classes: [String] = [
            options.contains(.lowercase) ? lowercaseSet : "",
            options.contains(.uppercase) ? uppercaseSet : "",
            options.contains(.digits) ? digitsSet : "",
            options.contains(.symbols) ? symbolSet : "",
        ].filter { !$0.isEmpty }
        guard classes.count <= length else {
            throw GenerateError.lengthTooShort(required: classes.count)
        }

        // HMAC-SHA256 计数器 DRBG：每次输出 32 字节独立块，按需连续取字节
        let key = SymmetricKey(size: .bits256)
        var counter: UInt64 = 0
        var block: [UInt8] = []
        var blockIndex = 0

        func nextByte() -> UInt8 {
            if blockIndex >= block.count {
                var bigEndianCounter = counter.bigEndian
                let counterData = withUnsafeBytes(of: &bigEndianCounter) { Data($0) }
                block = Array(HMAC<SHA256>.authenticationCode(for: counterData, using: key))
                counter += 1
                blockIndex = 0
            }
            let byte = block[blockIndex]
            blockIndex += 1
            return byte
        }

        func nextUInt64() -> UInt64 {
            var value: UInt64 = 0
            for _ in 0..<8 {
                value = (value << 8) | UInt64(nextByte())
            }
            return value
        }

        // 拒绝采样：使用完整 64 位随机数，count > 256（如 Fisher-Yates）同样无偏且不会死循环
        func randomIndex(_ count: Int) -> Int {
            if count <= 1 { return 0 }
            let bound = UInt64(count)
            let threshold = UInt64.max - (UInt64.max % bound)
            while true {
                let value = nextUInt64()
                if value < threshold {
                    return Int(value % bound)
                }
            }
        }

        let charsetArray = Array(charset)
        var chars: [Character] = []
        chars.reserveCapacity(length)

        // 先为每个选中字符集预留一个随机位置，保证每类至少出现一次
        for classChars in classes {
            let array = Array(classChars)
            chars.append(array[randomIndex(array.count)])
        }
        // 其余位置从完整字符集中均匀抽取
        while chars.count < length {
            chars.append(charsetArray[randomIndex(charsetArray.count)])
        }
        // Fisher-Yates 洗牌，避免必选字符固定出现在开头
        for i in stride(from: length - 1, through: 1, by: -1) {
            let j = randomIndex(i + 1)
            chars.swapAt(i, j)
        }
        return String(chars)
    }

    /// 构建字符集字符串
    public static func charset(for options: Option) -> String {
        var set = ""
        if options.contains(.lowercase) { set += lowercaseSet }
        if options.contains(.uppercase) { set += uppercaseSet }
        if options.contains(.digits) { set += digitsSet }
        if options.contains(.symbols) { set += symbolSet }
        return set
    }

    /// 字符集大小
    public static func charsetSize(for options: Option) -> Int {
        charset(for: options).count
    }

    /// 熵（bit）= 长度 × log2(字符集大小)
    public static func entropy(length: Int, charsetSize: Int) -> Double {
        Double(length) * log2(Double(max(charsetSize, 1)))
    }

    /// 强度分级：<40 弱，40-80 中，≥80 强
    public static func strength(entropy: Double) -> Strength {
        if entropy < 40 { return .weak }
        if entropy < 80 { return .medium }
        return .strong
    }
}
