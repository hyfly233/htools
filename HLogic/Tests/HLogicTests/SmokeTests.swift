//
//  SmokeTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/4/26.
//

import XCTest
@testable import HLogic

/// 冒烟测试：验证包可编译、测试链路可用
final class SmokeTests: XCTestCase {
    /// 验证 String 扩展随包正常编译并工作
    func testStringExtensionWorks() {
        let text = "  hello  "
        XCTAssertEqual(text.trimmed, "hello")
        XCTAssertTrue("   ".isBlank)
    }
}
