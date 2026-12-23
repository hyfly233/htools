//
//  JSONFormatterTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// JSON 格式化逻辑测试
final class JSONFormatterTests: XCTestCase {
    /// 格式化：压缩 JSON → 缩进美化（sortedKeys 使键按字母序）
    func testFormat() throws {
        let input = #"{"name":"htools","items":[1,2,3]}"#
        let formatted = try JSONFormatter.format(input, indent: 2)
        XCTAssertEqual(formatted, """
        {
          "items" : [
            1,
            2,
            3
          ],
          "name" : "htools"
        }
        """)
    }

    /// 压缩：美化 JSON → 单行
    func testMinify() throws {
        let input = """
        {
          "a": 1,
          "b": [true, null]
        }
        """
        let minified = try JSONFormatter.minify(input)
        XCTAssertEqual(minified, #"{"a":1,"b":[true,null]}"#)
    }

    /// 非法 JSON 抛出错误（带定位信息）
    func testInvalidJSONThrows() throws {
        XCTAssertThrowsError(try JSONFormatter.format("{invalid", indent: 2))
    }

    /// 空输入抛出错误
    func testEmptyThrows() throws {
        XCTAssertThrowsError(try JSONFormatter.format("", indent: 2))
    }

    /// 顶层标量也可格式化
    func testScalarRoot() throws {
        XCTAssertEqual(try JSONFormatter.format("42", indent: 2), "42")
        XCTAssertEqual(try JSONFormatter.format("\"text\"", indent: 2), "\"text\"")
    }

    /// 负缩进抛 FormatError 而非崩溃
    func testNegativeIndentThrows() throws {
        XCTAssertThrowsError(try JSONFormatter.format("{}", indent: -1))
    }

    /// 压缩输出键序稳定
    func testMinifySortedKeys() throws {
        XCTAssertEqual(try JSONFormatter.minify(#"{"b":1,"a":2}"#), #"{"a":2,"b":1}"#)
    }

    /// 缩进超上限抛错
    func testIndentUpperBoundThrows() throws {
        XCTAssertThrowsError(try JSONFormatter.format("{}", indent: 17))
    }

    /// 丢失/改写信息的输入产生提示，安全输入无提示
    func testLossyRewriteWarning() throws {
        XCTAssertNil(try JSONFormatter.lossyRewriteWarning(for: #"{"a":1,"b":2}"#))
        XCTAssertNotNil(try JSONFormatter.lossyRewriteWarning(for: #"{"a":1,"a":2}"#))
        XCTAssertNotNil(try JSONFormatter.lossyRewriteWarning(for: #"{"n":1.0}"#))
    }

    /// 严格模式遇到有损改写抛错，allowLossy 模式返回文本与警告
    func testStrictVsAllowLossy() throws {
        XCTAssertThrowsError(try JSONFormatter.format(#"{"n":1.0}"#, indent: 2))
        XCTAssertThrowsError(try JSONFormatter.minify(#"{"a":1,"a":2}"#))
        let out = try JSONFormatter.formatAllowLossy(#"{"n":1.0}"#, indent: 2)
        XCTAssertEqual(out.text, "{\n  \"n\" : 1\n}")
        XCTAssertNotNil(out.warning)
        XCTAssertNil(try JSONFormatter.formatAllowLossy(#"{"a":1}"#, indent: 2).warning)
    }

    /// 深层嵌套输入不会导致扫描栈溢出
    func testDeepNestingScanDoesNotCrash() throws {
        let deep = String(repeating: "[", count: 10_000) + String(repeating: "]", count: 10_000)
        // 只验证不会栈溢出；解析器拒绝时抛出错误可接受
        _ = try? JSONFormatter.lossyRewriteWarning(for: deep)
    }

    /// 重复键导致的数字集合变化只报告重复键原因
    func testDuplicateKeyWarningReasonOnlyDuplicate() throws {
        let out = try JSONFormatter.formatAllowLossy(#"{"a":1,"a":2}"#, indent: 2)
        XCTAssertTrue(out.warning?.contains("重复键") == true)
        XCTAssertFalse(out.warning?.contains("数字写法") == true)
    }

    /// 深层但合法的 JSON 仍可无损格式化，不被误判为有损
    func testDeepValidJSONIsNotMisclassifiedLossy() throws {
        let deep = String(repeating: "[", count: 200) + String(repeating: "]", count: 200)
        XCTAssertNil(try JSONFormatter.lossyRewriteWarning(for: deep))
        XCTAssertNoThrow(try JSONFormatter.format(deep, indent: 2))
    }

    /// 转义 key 与未转义同名 key 被检测为重复键
    func testEscapedDuplicateKeyDetected() throws {
        let json = #"{"\u0061":1,"a":2}"#
        XCTAssertThrowsError(try JSONFormatter.format(json, indent: 2))
        let out = try JSONFormatter.formatAllowLossy(json, indent: 2)
        XCTAssertTrue(out.warning?.contains("重复键") == true)
    }

    /// 负零与超长整数在严格模式下被识别为有损，allowLossy 给出警告
    func testIntegerNormalizationDetected() throws {
        XCTAssertThrowsError(try JSONFormatter.minify(#"{"n":-0}"#))
        let out = try JSONFormatter.minifyAllowLossy(#"{"n":-0}"#)
        XCTAssertEqual(out.text, #"{"n":0}"#)
        XCTAssertNotNil(out.warning)

        let huge = "{\"n\":" + String(repeating: "9", count: 40) + "}"
        XCTAssertThrowsError(try JSONFormatter.minify(huge))
    }
}
