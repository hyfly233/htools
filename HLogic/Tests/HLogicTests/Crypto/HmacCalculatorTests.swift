//
//  HmacCalculatorTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/5/26.
//

import XCTest
@testable import HLogic

/// HMAC 生成逻辑测试
final class HmacCalculatorTests: XCTestCase {
    /// RFC 4231 测试向量：HMAC-SHA256，key="key"，data="The quick brown fox jumps over the lazy dog"
    func testSHA256KnownVector() throws {
        let result = try HmacCalculator.hmac(
            message: "The quick brown fox jumps over the lazy dog",
            key: "key",
            algorithm: .sha256,
            output: .hex
        )
        XCTAssertEqual(result, "f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8")
    }

    /// HMAC-SHA512 已知向量
    func testSHA512KnownVector() throws {
        let result = try HmacCalculator.hmac(
            message: "The quick brown fox jumps over the lazy dog",
            key: "key",
            algorithm: .sha512,
            output: .hex
        )
        XCTAssertEqual(result, "b42af09057bac1e2d41708e48a902e09b5ff7f12ab428a4fe86653c73dd248fb82f948a549f7b791a5b41915ee4d1ec3935357e4e2317250d0372afa2ebeeb3a")
    }

    /// base64 输出（RFC 4231 派生向量）
    func testBase64Output() throws {
        let result = try HmacCalculator.hmac(
            message: "hello",
            key: "secret",
            algorithm: .sha256,
            output: .base64
        )
        XCTAssertEqual(result, "iKqz7ejTrflNJquQ07r9SiCDBww7zOnAFO4EpEOEfAs=")
    }

    /// 空消息
    func testEmptyMessage() throws {
        let result = try HmacCalculator.hmac(message: "", key: "k", algorithm: .sha256, output: .hex)
        XCTAssertEqual(result.count, 64)
    }
}
