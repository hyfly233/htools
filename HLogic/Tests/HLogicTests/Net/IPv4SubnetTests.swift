//
//  IPv4SubnetTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/8/26.
//

import XCTest
@testable import HLogic

/// IPv4 子网计算器逻辑测试
final class IPv4SubnetTests: XCTestCase {
    /// 标准 /24 子网
    func testSlash24() throws {
        let subnet = try IPv4Subnet.calculate(cidr: "192.168.1.0/24")
        XCTAssertEqual(subnet.networkAddress, "192.168.1.0")
        XCTAssertEqual(subnet.broadcastAddress, "192.168.1.255")
        XCTAssertEqual(subnet.subnetMask, "255.255.255.0")
        XCTAssertEqual(subnet.prefixLength, 24)
        XCTAssertEqual(subnet.hostCount, 254)
        XCTAssertEqual(subnet.firstHost, "192.168.1.1")
        XCTAssertEqual(subnet.lastHost, "192.168.1.254")
    }

    /// /30 子网（2 个可用主机）
    func testSlash30() throws {
        let subnet = try IPv4Subnet.calculate(cidr: "10.0.0.4/30")
        XCTAssertEqual(subnet.networkAddress, "10.0.0.4")
        XCTAssertEqual(subnet.broadcastAddress, "10.0.0.7")
        XCTAssertEqual(subnet.hostCount, 2)
        XCTAssertEqual(subnet.firstHost, "10.0.0.5")
        XCTAssertEqual(subnet.lastHost, "10.0.0.6")
    }

    /// 主机位被设置时自动归零（10.0.0.77/24 → 网络地址 10.0.0.0）
    func testHostBitsIgnored() throws {
        let subnet = try IPv4Subnet.calculate(cidr: "10.0.0.77/24")
        XCTAssertEqual(subnet.networkAddress, "10.0.0.0")
        XCTAssertEqual(subnet.broadcastAddress, "10.0.0.255")
    }

    /// 非法 CIDR 抛错
    func testInvalidCIDRThrows() throws {
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "not-an-ip"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "192.168.1.0/33"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "256.1.1.0/24"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "192.168.1.0/"))
    }

    /// /32 单主机（无可用主机地址）
    func testSlash32() throws {
        let subnet = try IPv4Subnet.calculate(cidr: "1.2.3.4/32")
        XCTAssertEqual(subnet.hostCount, 0)
    }

    /// /31 按 RFC 3021 两个地址都可用
    func testSlash31PointToPoint() throws {
        let subnet = try IPv4Subnet.calculate(cidr: "10.0.0.0/31")
        XCTAssertEqual(subnet.hostCount, 2)
        XCTAssertEqual(subnet.firstHost, "10.0.0.0")
        XCTAssertEqual(subnet.lastHost, "10.0.0.1")
    }

    /// 非法 octet / 空段必须拒绝，不能 compactMap 吞掉
    func testMalformedOctetsRejected() throws {
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "1.2.3.4.abc/24"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "1.2.3.4./24"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: ".1.2.3.4/24"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "1.2.3.256/24"))
    }

    /// 前缀必须是纯 ASCII 数字且不允许前导零/加号
    func testStrictPrefixParsing() throws {
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "1.2.3.4/+24"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "1.2.3.4/024"))
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "1.2.3.4/abc"))
    }

    /// 八位组前导零被拒绝
    func testLeadingZeroOctetsRejected() throws {
        XCTAssertThrowsError(try IPv4Subnet.calculate(cidr: "192.168.001.010/24"))
    }
}
