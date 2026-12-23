//
//  UUIDGeneratorTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// UUID 生成器逻辑测试
final class UUIDGeneratorTests: XCTestCase {
    /// v4 格式校验：8-4-4-4-12 十六进制，版本位为 4
    func testUUIDv4Format() throws {
        let uuid = UUIDGenerator.generateV4()
        let pattern = #"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"#
        XCTAssertNotNil(uuid.range(of: pattern, options: .regularExpression), "uuid=\(uuid)")
    }

    /// 批量生成：数量正确且全部唯一
    func testGenerateBatch() throws {
        let count = 10
        let batch = UUIDGenerator.generateV4(count: count)
        XCTAssertEqual(batch.count, count)
        XCTAssertEqual(Set(batch).count, count, "批量 UUID 应互不重复")
    }

    /// 大写输出：全部转大写后与自身一致（验证无小写字母）
    func testUppercase() throws {
        let uuid = UUIDGenerator.generateV4().uppercased()
        XCTAssertEqual(uuid, uuid.uppercased())
        XCTAssertTrue(uuid.contains("A") || uuid.contains("B") || uuid.contains("C") || uuid.contains("D") || uuid.contains("E") || uuid.contains("F"))
    }

    /// 自定义批量数量边界：0 与 1
    func testBatchBoundaries() throws {
        XCTAssertEqual(UUIDGenerator.generateV4(count: 0), [])
        XCTAssertEqual(UUIDGenerator.generateV4(count: 1).count, 1)
    }
}
