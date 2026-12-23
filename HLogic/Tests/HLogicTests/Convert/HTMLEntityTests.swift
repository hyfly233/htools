//
//  HTMLEntityTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// HTML 实体编解码逻辑测试
final class HTMLEntityTests: XCTestCase {
    /// 常用实体解码
    func testDecodeCommonEntities() throws {
        XCTAssertEqual(HTMLEntity.decode("a &amp; b &lt; c &gt; d"), "a & b < c > d")
        XCTAssertEqual(HTMLEntity.decode("&quot;quoted&quot;"), "\"quoted\"")
        XCTAssertEqual(HTMLEntity.decode("&apos;it&apos;s&apos;"), "'it's'")
    }

    /// 数字实体解码（十进制与十六进制）
    func testDecodeNumericEntities() throws {
        XCTAssertEqual(HTMLEntity.decode("&#65;&#x42;"), "AB")
        XCTAssertEqual(HTMLEntity.decode("&#x1F600;"), "😀")
    }

    /// 编码：特殊字符转实体
    func testEncodeSpecialCharacters() throws {
        XCTAssertEqual(HTMLEntity.encode("<b> & \"quotes\"", options: .escapeQuotes),
                       "&lt;b&gt; &amp; &quot;quotes&quot;")
    }

    /// 不转义引号模式
    func testEncodeWithoutQuotes() throws {
        XCTAssertEqual(HTMLEntity.encode("\"a\"", options: .noQuotes), "\"a\"")
    }

    /// 未知实体原样保留
    func testUnknownEntityPreserved() throws {
        XCTAssertEqual(HTMLEntity.decode("&nosuchentity;"), "&nosuchentity;")
    }

    /// 32 字符窗口外仍有实体时继续扫描后面的内容
    func testLongUnknownPrefixDoesNotStopLaterDecode() throws {
        let input = "&" + String(repeating: "x", count: 40) + "&amp;"
        XCTAssertEqual(HTMLEntity.decode(input), input.replacingOccurrences(of: "&amp;", with: "&"))
    }

    /// 连续 & 与未知实体原样保留
    func testUnknownEntityAndAmpersand() throws {
        XCTAssertEqual(HTMLEntity.decode("&&amp;&unknown;"), "&&&unknown;")
    }

    /// 数字实体非法 scalar 替换为 U+FFFD，带符号的数字实体保持原样
    func testNumericEntityValidation() throws {
        XCTAssertEqual(HTMLEntity.decode("&#0;"), "\u{FFFD}")
        XCTAssertEqual(HTMLEntity.decode("&#x110000;"), "\u{FFFD}")
        XCTAssertEqual(HTMLEntity.decode("&#+65;"), "&#+65;")
    }

    /// 数字实体溢出 UInt32 时替换为 U+FFFD
    func testOverflowNumericEntityBecomesReplacement() throws {
        XCTAssertEqual(HTMLEntity.decode("&#99999999999999999999;"), "\u{FFFD}")
        XCTAssertEqual(HTMLEntity.decode("&#xFFFFFFFFFFFF;"), "\u{FFFD}")
    }

    /// C1 数字实体按 HTML5 Windows-1252 映射
    func testC1NumericEntityMapping() throws {
        XCTAssertEqual(HTMLEntity.decode("&#128;&#146;&#151;"), "€’—")
    }

    /// 特殊 ASCII 字符与组合符成簇时仍转义
    func testEscapingWithCombiningMark() throws {
        let input = "<\u{0301}&\u{0301}\"\u{0301}"
        XCTAssertEqual(HTMLEntity.encode(input), "&lt;\u{0301}&amp;\u{0301}&quot;\u{0301}")
    }
}
