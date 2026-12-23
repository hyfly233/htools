//
//  PasswordGeneratorTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/5/26.
//

import XCTest
@testable import HLogic

/// 密码生成器 + 强度分析逻辑测试
final class PasswordGeneratorTests: XCTestCase {
    /// 生成长度正确且只含所选字符集
    func testGenerateWithLengthAndCharset() throws {
        let password = try PasswordGenerator.generate(length: 16, options: [.lowercase, .digits])
        XCTAssertEqual(password.count, 16)
        XCTAssertTrue(password.allSatisfy { $0.isLowercase || $0.isNumber })
    }

    /// 全部字符集
    func testGenerateFullCharset() throws {
        let password = try PasswordGenerator.generate(length: 20, options: [.lowercase, .uppercase, .digits, .symbols])
        XCTAssertEqual(password.count, 20)
    }

    /// 非法长度（0 或负）抛错
    func testInvalidLength() throws {
        XCTAssertThrowsError(try PasswordGenerator.generate(length: 0, options: [.lowercase]))
        XCTAssertThrowsError(try PasswordGenerator.generate(length: -5, options: [.lowercase]))
    }

    /// 至少包含每个选中字符集的一个字符（现在由算法确定性保证）
    func testContainsEveryCharset() throws {
        let options: PasswordGenerator.Option = [.lowercase, .uppercase, .digits, .symbols]
        for length in 4...80 {
            let password = try PasswordGenerator.generate(length: length, options: options)
            XCTAssertTrue(password.contains { $0.isLowercase }, "length=\(length)")
            XCTAssertTrue(password.contains { $0.isUppercase }, "length=\(length)")
            XCTAssertTrue(password.contains { $0.isNumber }, "length=\(length)")
            XCTAssertTrue(password.contains { !$0.isLetter && !$0.isNumber }, "length=\(length)")
        }
    }

    /// 长度小于选中字符集数量时必须报错而不是静默缺类别
    func testLengthShorterThanSelectedClassesThrows() throws {
        XCTAssertThrowsError(
            try PasswordGenerator.generate(length: 3, options: [.lowercase, .uppercase, .digits, .symbols])
        )
    }

    /// 超过 32 字符的密码长度足够时仍不超出字符集且每类齐全
    func testLongPasswordNotLimitedTo32Bytes() throws {
        let options: PasswordGenerator.Option = [.lowercase, .digits]
        let password = try PasswordGenerator.generate(length: 100, options: options)
        XCTAssertEqual(password.count, 100)
        XCTAssertTrue(password.allSatisfy { $0.isLowercase || $0.isNumber })
    }

    /// 熵计算：长度 × log2(字符集大小)
    func testEntropy() throws {
        // 小写 26 个字符，长度 10 → 10 × log2(26) ≈ 47
        let entropy = PasswordGenerator.entropy(length: 10, charsetSize: 26)
        XCTAssertEqual(entropy, 10 * log2(26), accuracy: 1e-9)
    }

    /// 强度分级：弱/中/强
    func testStrengthLevels() throws {
        XCTAssertEqual(PasswordGenerator.strength(entropy: 30), .weak)
        XCTAssertEqual(PasswordGenerator.strength(entropy: 60), .medium)
        XCTAssertEqual(PasswordGenerator.strength(entropy: 90), .strong)
    }

    /// 字符集大小计算
    func testCharsetSize() throws {
        let size = PasswordGenerator.charsetSize(for: [.lowercase, .uppercase, .digits])
        XCTAssertEqual(size, 26 + 26 + 10)
    }

    /// 长度大于 256 时 Fisher-Yates 采样不能死循环
    func testLengthAbove256DoesNotHang() throws {
        let password = try PasswordGenerator.generate(length: 300, options: [.lowercase, .uppercase, .digits, .symbols])
        XCTAssertEqual(password.count, 300)
        XCTAssertTrue(password.contains { $0.isLowercase })
        XCTAssertTrue(password.contains { $0.isUppercase })
        XCTAssertTrue(password.contains { $0.isNumber })
        XCTAssertTrue(password.contains { !$0.isLetter && !$0.isNumber })
    }
}
