//
//  URLCodecTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// URL 编码/解码逻辑测试
final class URLCodecTests: XCTestCase {
    /// 编码中文与特殊字符
    func testURLEncode() throws {
        XCTAssertEqual(URLCodec.encode("https://example.com/路径?q=你好 世界"),
                       "https://example.com/%E8%B7%AF%E5%BE%84?q=%E4%BD%A0%E5%A5%BD%20%E4%B8%96%E7%95%8C")
    }

    /// 解码还原
    func testURLDecode() throws {
        XCTAssertEqual(URLCodec.decode("https://example.com/%E8%B7%AF%E5%BE%84?q=%E4%BD%A0%E5%A5%BD"),
                       "https://example.com/路径?q=你好")
    }

    /// 空输入边界
    func testURLEmpty() throws {
        XCTAssertEqual(URLCodec.encode(""), "")
        XCTAssertEqual(URLCodec.decode(""), "")
    }

    /// 非法百分号序列解码返回 nil
    func testURLDecodeInvalid() throws {
        XCTAssertNil(URLCodec.decode("%zz"))
    }

    /// 只编码查询参数模式（+ 保留为空格语义）
    func testURLQueryEncode() throws {
        XCTAssertEqual(URLCodec.encodeQuery("a b+c"), "a+b%2Bc")
    }

    /// 字面 % 需要被编码，encode/decode 往返无损
    func testURLLiteralPercentRoundTrip() throws {
        XCTAssertEqual(URLCodec.encode("100%"), "100%25")
        XCTAssertEqual(URLCodec.decode(URLCodec.encode("100%")), "100%")
    }

    /// 查询模式：字面 % 与 + 区分，+ 按空格解码
    func testURLQueryPercentAndPlusRoundTrip() throws {
        XCTAssertEqual(URLCodec.encodeQuery("100% a+b"), "100%25+a%2Bb")
        XCTAssertEqual(URLCodec.decodeQuery("100%25+a%2Bb"), "100% a+b")
        XCTAssertEqual(URLCodec.decodeQuery("a+b%2Bc"), "a b+c")
    }
}
