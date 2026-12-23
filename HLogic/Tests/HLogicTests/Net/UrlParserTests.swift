//
//  UrlParserTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/8/26.
//

import XCTest
@testable import HLogic

/// URL 解析器逻辑测试
final class UrlParserTests: XCTestCase {
    /// 完整 URL 拆解
    func testParseFullURL() throws {
        let parsed = try UrlParser.parse("https://user:pass@example.com:8080/path/to?q=1&lang=zh#section")
        XCTAssertEqual(parsed.scheme, "https")
        XCTAssertEqual(parsed.host, "example.com")
        XCTAssertEqual(parsed.port, 8080)
        XCTAssertEqual(parsed.path, "/path/to")
        XCTAssertEqual(parsed.query, "q=1&lang=zh")
        XCTAssertEqual(parsed.fragment, "section")
        XCTAssertEqual(parsed.username, "user")
        XCTAssertEqual(parsed.password, "pass")
    }

    /// 无端口时返回默认端口（http 80 / https 443）
    func testDefaultPort() throws {
        XCTAssertEqual(try UrlParser.parse("http://example.com").port, 80)
        XCTAssertEqual(try UrlParser.parse("https://example.com").port, 443)
    }

    /// 查询参数拆解为键值对
    func testQueryParameters() throws {
        let parsed = try UrlParser.parse("https://example.com/search?a=1&b=hello%20world&c=")
        XCTAssertEqual(parsed.queryParameters["a"], "1")
        XCTAssertEqual(parsed.queryParameters["b"], "hello world")
        XCTAssertEqual(parsed.queryParameters["c"], "")
    }

    /// 非法 URL 抛错
    func testInvalidURLThrows() throws {
        XCTAssertThrowsError(try UrlParser.parse("not a url"))
        XCTAssertThrowsError(try UrlParser.parse(""))
    }

    /// 无查询字符串
    func testNoQuery() throws {
        let parsed = try UrlParser.parse("https://example.com/")
        XCTAssertNil(parsed.query)
        XCTAssertTrue(parsed.queryParameters.isEmpty)
    }

    /// 重复查询参数按顺序保留在 queryItems，dict 兼容保留
    func testDuplicateQueryItemsKept() throws {
        let parsed = try UrlParser.parse("https://example.com/?tag=a&tag=b&x=hello+world")
        XCTAssertEqual(parsed.queryItems.map(\.name), ["tag", "tag", "x"])
        XCTAssertEqual(parsed.queryItems.map(\.value), ["a", "b", "hello world"])
        XCTAssertEqual(parsed.queryParameters["tag"], "b")
        XCTAssertEqual(parsed.queryParameters["x"], "hello world")
    }

    /// 路径保留原始百分号编码
    func testRawPathPreserved() throws {
        let parsed = try UrlParser.parse("https://example.com/a%2Fb")
        XCTAssertEqual(parsed.path, "/a%2Fb")
    }

    /// 查询参数只解码一次，编码分隔符不会破坏结构
    func testEncodedDelimitersInQueryDecodedOnce() throws {
        let parsed = try UrlParser.parse("https://example.com/?q=a%26b&x=hello%2Bworld&y=a%3Db&z=%2526")
        XCTAssertEqual(parsed.queryItems.map(\.name), ["q", "x", "y", "z"])
        XCTAssertEqual(parsed.queryItems.map(\.value), ["a&b", "hello+world", "a=b", "%26"])
        XCTAssertEqual(parsed.query, "q=a%26b&x=hello%2Bworld&y=a%3Db&z=%2526")
    }
}
