//
//  HashCalculatorTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// Hash 计算逻辑测试
final class HashCalculatorTests: XCTestCase {
    /// SHA256 已知向量（RFC 6234: "abc"）
    func testSHA256() throws {
        XCTAssertEqual(
            HashCalculator.sha256("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    /// SHA1 已知向量（RFC 3174: "abc"）
    func testSHA1() throws {
        XCTAssertEqual(
            HashCalculator.sha1("abc"),
            "a9993e364706816aba3e25717850c26c9cd0d89d"
        )
    }

    /// MD5 已知向量（RFC 1321: "abc"）
    func testMD5() throws {
        XCTAssertEqual(
            HashCalculator.md5("abc"),
            "900150983cd24fb0d6963f7d28e17f72"
        )
    }

    /// 空字符串 SHA256
    func testEmptyString() throws {
        XCTAssertEqual(
            HashCalculator.sha256(""),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
    }

    /// 所有算法长度一致且为 16 进制
    func testHexLengths() throws {
        XCTAssertEqual(HashCalculator.sha256("x").count, 64)
        XCTAssertEqual(HashCalculator.sha1("x").count, 40)
        XCTAssertEqual(HashCalculator.md5("x").count, 32)
    }
}
