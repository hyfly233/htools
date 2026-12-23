//
//  YamlConverterTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/5/26.
//

import XCTest
@testable import HLogic

/// JSON ↔ YAML 转换逻辑测试（自研最小 YAML 子集）
///
/// 支持：缩进式 block mapping/sequence、key: value、- item、
///       字符串/数字/布尔/null、# 注释、双引号转义
/// 不支持：锚点/别名/标签/多行块标量（|、>）
final class YamlConverterTests: XCTestCase {
    // MARK: - JSON → YAML

    /// 简单对象转换
    func testJsonToYamlSimple() throws {
        let json = #"{"name":"htools","version":1}"#
        let yaml = try YamlConverter.jsonToYaml(json)
        XCTAssertEqual(yaml, """
        name: htools
        version: 1
        """)
    }

    /// 嵌套对象 + 数组
    func testJsonToYamlNested() throws {
        let json = #"{"server":{"host":"10.0.0.1","ports":[80,443],"ssl":true}}"#
        let yaml = try YamlConverter.jsonToYaml(json)
        XCTAssertEqual(yaml, """
        server:
          host: 10.0.0.1
          ports:
            - 80
            - 443
          ssl: true
        """)
    }

    /// 空对象/空数组
    func testJsonToYamlEmpty() throws {
        XCTAssertEqual(try YamlConverter.jsonToYaml("{}"), "{}")
        XCTAssertEqual(try YamlConverter.jsonToYaml("[]"), "[]")
    }

    /// 字符串转义：含冒号/引号的字符串
    func testJsonToYamlStringEscaping() throws {
        let json = #"{"key":"a: b"}"#
        let yaml = try YamlConverter.jsonToYaml(json)
        XCTAssertEqual(yaml, #"key: "a: b""#)
    }

    // MARK: - YAML → JSON

    /// 简单 block mapping
    func testYamlToJsonSimple() throws {
        let yaml = """
        name: htools
        version: 1
        """
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["name"] as? String, "htools")
        XCTAssertEqual(reparsed?["version"] as? Int, 1)
    }

    /// 嵌套 + 数组（JSONSerialization 输出字典无序，按实际输出断言）
    func testYamlToJsonNested() throws {
        let yaml = """
        server:
          host: 10.0.0.1
          ports:
            - 80
            - 443
          ssl: true
        """
        let json = try YamlConverter.yamlToJson(yaml)
        // 解析后与原 JSON 语义等价（字典键序由 JSONSerialization 决定）
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        let server = reparsed?["server"] as? [String: Any]
        XCTAssertEqual(server?["host"] as? String, "10.0.0.1")
        XCTAssertEqual(server?["ports"] as? [Int], [80, 443])
        XCTAssertEqual(server?["ssl"] as? Bool, true)
    }

    /// 值类型推断：数字/布尔/null/字符串
    func testYamlToJsonTypes() throws {
        let yaml = """
        int: 42
        float: 3.14
        bool_true: true
        bool_false: false
        null_val: null
        str: hello
        """
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["int"] as? Int, 42)
        XCTAssertEqual(reparsed?["bool_true"] as? Bool, true)
        XCTAssertEqual(reparsed?["bool_false"] as? Bool, false)
        XCTAssertTrue(reparsed?["null_val"] is NSNull)
        XCTAssertEqual(reparsed?["str"] as? String, "hello")
        // float 用近似比较（JSONSerialization 可能输出 3.1400000000000001）
        XCTAssertEqual(reparsed?["float"] as? Double ?? 0, 3.14, accuracy: 1e-9)
    }

    /// 注释剔除
    func testYamlComments() throws {
        let yaml = """
        name: htools # 行尾注释
        # 整行注释
        version: 2
        """
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["name"] as? String, "htools")
        XCTAssertEqual(reparsed?["version"] as? Int, 2)
    }

    /// 双引号字符串
    func testYamlQuotedString() throws {
        let yaml = #"key: "a: b" # 注释"#
        let json = try YamlConverter.yamlToJson(yaml)
        XCTAssertEqual(json, #"{"key":"a: b"}"#)
    }

    // MARK: - 往返一致性

    /// JSON → YAML → JSON 往返一致（语义等价，键序由 JSONSerialization 决定）
    func testRoundTrip() throws {
        let original = #"{"a":{"b":[1,2,{"c":true}],"d":"x: y"},"e":null}"#
        let yaml = try YamlConverter.jsonToYaml(original)
        let back = try YamlConverter.yamlToJson(yaml)
        let expected = try JSONSerialization.jsonObject(with: Data(original.utf8)) as AnyObject
        let actual = try JSONSerialization.jsonObject(with: Data(back.utf8)) as AnyObject
        XCTAssertEqual(actual.description, expected.description)
    }

    // MARK: - 错误处理

    /// 非法 JSON
    func testInvalidJsonThrows() throws {
        XCTAssertThrowsError(try YamlConverter.jsonToYaml("{invalid"))
    }

    /// 不支持的特性：多行块标量（|）应报错而非静默错解
    func testBlockScalarUnsupported() throws {
        let yaml = """
        key: |
          line1
          line2
        """
        XCTAssertThrowsError(try YamlConverter.yamlToJson(yaml))
    }

    /// 空输入
    func testEmptyInput() throws {
        XCTAssertThrowsError(try YamlConverter.jsonToYaml(""))
        XCTAssertThrowsError(try YamlConverter.yamlToJson(""))
    }

    /// 顶层标量 YAML → JSON 不崩溃
    func testTopLevelScalarDoesNotCrash() throws {
        let json = try YamlConverter.yamlToJson("hello")
        XCTAssertEqual(json, "\"hello\"")
    }

    /// 嵌套空容器输出与往返不变成字符串
    func testNestedEmptyContainersRoundTrip() throws {
        let json = #"{"emptyMap":{},"emptyArr":[],"list":[{}],"map":{"nested":[]}}"#
        let yaml = try YamlConverter.jsonToYaml(json)
        XCTAssertTrue(yaml.contains("emptyMap: {}"), yaml)
        XCTAssertTrue(yaml.contains("emptyArr: []"), yaml)
        XCTAssertTrue(yaml.contains("- {}"), yaml)
        let back = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(back.utf8)) as? [String: Any]
        XCTAssertTrue((reparsed?["emptyMap"] as? [String: Any])?.isEmpty == true)
        XCTAssertTrue((reparsed?["emptyArr"] as? [Any])?.isEmpty == true)
        let list = reparsed?["list"] as? [Any]
        XCTAssertTrue((list?.first as? [String: Any])?.isEmpty == true)
    }

    /// 流式内联与多文档应报不支持而不是静默错解
    func testUnsupportedFlowAndMultiDocThrow() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("key: {a: 1}"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("key: [1, 2]"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("{a: 1}"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("---\nkey: v"))
    }

    /// 引号内转义引号后的 # 和 : 不应被误判
    func testEscapedQuotesInCommentAndColonScan() throws {
        let yaml = #"key: "a \" # b""#
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["key"] as? String, #"a " # b"#)
    }

    /// 需要引号的字符串（换行、# 开头、大小写布尔/null）往返保持一致
    func testYamlStringQuotingRoundTrip() throws {
        let original: [String: Any] = [
            "newline": "a\nb",
            "hash": "#foo",
            "upperNull": "NULL",
            "titleTrue": "True",
            "tab": "a\tb",
        ]
        let data = try JSONSerialization.data(withJSONObject: original, options: [.sortedKeys, .fragmentsAllowed])
        let json = String(data: data, encoding: .utf8)!
        let yaml = try YamlConverter.jsonToYaml(json)
        let back = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(back.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["newline"] as? String, "a\nb")
        XCTAssertEqual(reparsed?["hash"] as? String, "#foo")
        XCTAssertEqual(reparsed?["upperNull"] as? String, "NULL")
        XCTAssertEqual(reparsed?["titleTrue"] as? String, "True")
        XCTAssertEqual(reparsed?["tab"] as? String, "a\tb")
    }

    /// YAML 不允许 Tab 缩进，应显式报错
    func testTabIndentationRejected() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("\tkey: value"))
    }

    /// 序列内联映射吸收后续 key
    func testInlineMappingInSequenceAbsorbsContinuation() throws {
        let yaml = """
        items:
          - name: app
            port: 80
          - name: db
            port: 5432
        """
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        let items = reparsed?["items"] as? [[String: Any]]
        XCTAssertEqual(items?.count, 2)
        XCTAssertEqual(items?[0]["name"] as? String, "app")
        XCTAssertEqual(items?[0]["port"] as? Int, 80)
        XCTAssertEqual(items?[1]["name"] as? String, "db")
        XCTAssertEqual(items?[1]["port"] as? Int, 5432)
    }

    /// 非有限数字字面量保持字符串
    func testNonFiniteNumbersStayStrings() throws {
        let yaml = """
        inf: inf
        nan: nan
        overflow: 1e999
        """
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["inf"] as? String, "inf")
        XCTAssertEqual(reparsed?["nan"] as? String, "nan")
        XCTAssertEqual(reparsed?["overflow"] as? String, "1e999")
    }

    /// 以冒号结尾的普通字符串需要加引号，往返保持字符串
    func testScalarEndingWithColonRoundTrip() throws {
        let yaml = try YamlConverter.jsonToYaml(#"["foo:"]"#)
        let back = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(back.utf8)) as? [String]
        XCTAssertEqual(reparsed, ["foo:"])
    }

    /// 普通标量中的撇号不开启引号模式，行尾注释仍被剥离
    func testApostropheInPlainScalarDoesNotBreakComment() throws {
        let yaml = "key: it's # note"
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["key"] as? String, "it's")
    }

    /// 未知转义报错，常见 Unicode 转义正常解码
    func testEscapesHandledStrictly() throws {
        let decoded = try YamlConverter.yamlToJson(#"key: "\u0041""#)
        let reparsed = try JSONSerialization.jsonObject(with: Data(decoded.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["key"] as? String, "A")
        XCTAssertThrowsError(try YamlConverter.yamlToJson(#"key: "\q""#))
        XCTAssertThrowsError(try YamlConverter.yamlToJson(#"key: "a" "b""#))
    }

    /// 超出 Int64 的整数报错而不是静默转成不精确 Double
    func testHugeIntegerRejected() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("key: 18446744073709551615"))
    }

    /// 顶层/块值中的锚点、别名、标签、块标量必须拒绝
    func testBlockValueUnsupportedFeaturesRejected() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("key:\n  *alias"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("-\n  !tag"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("&anchor"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("key:\n  |"))
    }

    /// 引号 key 的转义错误不能静默回退
    func testQuotedKeyEscapeErrorsThrow() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("\"bad\\q\": value"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("\"bad\\u12\": value"))
    }

    /// 重复映射键必须报错
    func testDuplicateMappingKeysThrow() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("a: 1\na: 2"))
    }

    /// 控制字符与 Unicode 行分隔符往返保持原样
    func testControlCharactersRoundTrip() throws {
        let json = try YamlConverter.jsonToYaml("\"a\\u0000b\\u2028c\"")
        let back = try YamlConverter.yamlToJson(json)
        let value = try JSONSerialization.jsonObject(with: Data(back.utf8), options: [.fragmentsAllowed]) as? String
        XCTAssertEqual(value, "a\u{0}b\u{2028}c")
    }

    /// YAML 保留标量字符串往返仍保持字符串
    func testYAMLReservedScalarStringsQuoted() throws {
        for value in [".inf", ".nan", "0o17", "0x10", "yes", "No", "on", "OFF"] {
            let json = #"{"v":"\#(value)"}"#
            let yaml = try YamlConverter.jsonToYaml(json)
            let back = try YamlConverter.yamlToJson(yaml)
            let reparsed = try JSONSerialization.jsonObject(with: Data(back.utf8)) as? [String: Any]
            XCTAssertEqual(reparsed?["v"] as? String, value, "value=\(value)")
        }
    }

    /// 紧凑嵌套序列与带额外空格的内联映射
    func testCompactNestedSequenceAndSpacedInlineMapping() throws {
        let nested = try YamlConverter.yamlToJson("- - 1")
        let nestedReparsed = try JSONSerialization.jsonObject(with: Data(nested.utf8)) as? [[Int]]
        XCTAssertEqual(nestedReparsed, [[1]])
        let yaml = """
        -   a: 1
            b: 2
        """
        let mapping = try YamlConverter.yamlToJson(yaml)
        let list = try JSONSerialization.jsonObject(with: Data(mapping.utf8)) as? [[String: Any]]
        XCTAssertEqual(list?.first?["a"] as? Int, 1)
        XCTAssertEqual(list?.first?["b"] as? Int, 2)
    }

    /// 映射 key 的锚点/别名/标签必须拒绝
    func testAnchorKeysRejected() throws {
        XCTAssertThrowsError(try YamlConverter.yamlToJson("&a key: value"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("*a: value"))
        XCTAssertThrowsError(try YamlConverter.yamlToJson("!!str key: value"))
    }

    /// 带注释的空容器与普通标量中的引号
    func testEmptyContainerWithCommentAndPlainScalarQuote() throws {
        XCTAssertEqual(try YamlConverter.yamlToJson("{} # comment"), "{}")
        let yaml = "key: a - 'b # c"
        let json = try YamlConverter.yamlToJson(yaml)
        let reparsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        XCTAssertEqual(reparsed?["key"] as? String, "a - 'b")
    }

    /// 嵌套层级过深时报错而不是栈溢出
    func testDeepNestingRejected() throws {
        let deep = String(repeating: "- ", count: 200) + "1"
        XCTAssertThrowsError(try YamlConverter.yamlToJson(deep))
    }
}
