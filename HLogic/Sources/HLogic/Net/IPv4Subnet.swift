//
//  IPv4Subnet.swift
//  HLogic
//
//  Created by fly hy on 8/8/26.
//

import Foundation

// MARK: - IPv4 子网计算器

/// IPv4 CIDR 子网计算：网络地址 / 广播地址 / 掩码 / 可用主机范围
public enum IPv4Subnet {
    /// 计算结果
    public struct SubnetResult: Sendable {
        /// 网络地址
        public let networkAddress: String
        /// 广播地址
        public let broadcastAddress: String
        /// 子网掩码
        public let subnetMask: String
        /// 前缀长度
        public let prefixLength: Int
        /// 可用主机数（/32 为 0；/31 按 RFC 3021 为 2）
        public let hostCount: Int
        /// 首可用主机 IP（/32 时为空串）
        public let firstHost: String
        /// 末可用主机 IP（/32 时为空串）
        public let lastHost: String

        public init(
            networkAddress: String,
            broadcastAddress: String,
            subnetMask: String,
            prefixLength: Int,
            hostCount: Int,
            firstHost: String,
            lastHost: String
        ) {
            self.networkAddress = networkAddress
            self.broadcastAddress = broadcastAddress
            self.subnetMask = subnetMask
            self.prefixLength = prefixLength
            self.hostCount = hostCount
            self.firstHost = firstHost
            self.lastHost = lastHost
        }
    }

    /// 解析错误
    public enum ParseError: LocalizedError, Sendable {
        case invalidFormat
        case invalidPrefix

        public var errorDescription: String? {
            switch self {
            case .invalidFormat:
                return "CIDR 格式错误（期望 a.b.c.d/prefix）"
            case .invalidPrefix:
                return "前缀长度必须在 0...32 之间"
            }
        }
    }

    /// 计算子网；非法 CIDR 抛 ParseError
    public static func calculate(cidr: String) throws -> SubnetResult {
        // 拆分 CIDR
        let parts = cidr.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { throw ParseError.invalidFormat }
        let prefixText = parts[1]
        let isDigits = !prefixText.isEmpty && prefixText.utf8.allSatisfy { $0 >= 0x30 && $0 <= 0x39 }
        let hasLeadingZero = prefixText.count > 1 && prefixText.hasPrefix("0")
        guard isDigits, !hasLeadingZero else { throw ParseError.invalidFormat }
        guard let prefix = Int(prefixText), (0...32).contains(prefix) else {
            throw ParseError.invalidPrefix
        }
        guard let ipInt = ipToInt(parts[0]) else {
            throw ParseError.invalidFormat
        }

        // 掩码：前 prefix 位为 1
        let mask: UInt32 = prefix == 0 ? 0 : (UInt32.max << (32 - prefix))
        let network = ipInt & mask
        let broadcast = network | ~mask

        // 主机数：/32 特殊；/31 按 RFC 3021 两端都可用；一般 = 2^(32-prefix) - 2
        let hostCount: Int
        if prefix == 32 {
            hostCount = 0
        } else if prefix == 31 {
            hostCount = 2
        } else {
            hostCount = (1 << (32 - prefix)) - 2
        }

        let firstHost: String
        let lastHost: String
        if prefix == 31 {
            firstHost = intToIP(network)
            lastHost = intToIP(broadcast)
        } else if hostCount > 0 {
            firstHost = intToIP(network + 1)
            lastHost = intToIP(broadcast - 1)
        } else {
            firstHost = ""
            lastHost = ""
        }

        return SubnetResult(
            networkAddress: intToIP(network),
            broadcastAddress: intToIP(broadcast),
            subnetMask: intToIP(mask),
            prefixLength: prefix,
            hostCount: hostCount,
            firstHost: firstHost,
            lastHost: lastHost
        )
    }

    /// 点分十进制 → UInt32（严格 4 段，每段 0...255，不允许空段/多余段/非法字符）
    private static func ipToInt(_ ip: String) -> UInt32? {
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var octets: [UInt32] = []
        octets.reserveCapacity(4)
        for part in parts {
            guard !part.isEmpty,
                  part.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
                  !(part.count > 1 && part.hasPrefix("0")),
                  let value = UInt32(part),
                  value <= 255 else {
                return nil
            }
            octets.append(value)
        }
        return (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3]
    }

    /// UInt32 → 点分十进制
    private static func intToIP(_ value: UInt32) -> String {
        "\(value >> 24 & 0xFF).\(value >> 16 & 0xFF).\(value >> 8 & 0xFF).\(value & 0xFF)"
    }
}
