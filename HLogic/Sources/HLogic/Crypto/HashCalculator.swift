//
//  HashCalculator.swift
//  HLogic
//
//  Created by fly hy on 8/4/26.
//

import Foundation
import CryptoKit

// MARK: - Hash 计算

/// Hash 计算：MD5 / SHA1 / SHA256（CryptoKit，零桥接）
///
/// MD5 与 SHA1 仅用于校验和 / 兼容旧系统，禁止用于密码、签名或防篡改场景。
public enum HashCalculator {
    /// 计算 SHA256 摘要（小写 hex）
    public static func sha256(_ text: String) -> String {
        sha256(Data(text.utf8))
    }

    /// 对字节计算 SHA256 摘要（小写 hex）
    public static func sha256(_ data: Data) -> String {
        hex(Array(SHA256.hash(data: data)))
    }

    /// 计算 SHA1 摘要（小写 hex）；仅用于校验和 / 兼容旧系统
    public static func sha1(_ text: String) -> String {
        sha1(Data(text.utf8))
    }

    /// 对字节计算 SHA1 摘要（小写 hex）；仅用于校验和 / 兼容旧系统
    public static func sha1(_ data: Data) -> String {
        hex(Array(Insecure.SHA1.hash(data: data)))
    }

    /// 计算 MD5 摘要（小写 hex）；仅用于校验和 / 兼容旧系统
    public static func md5(_ text: String) -> String {
        md5(Data(text.utf8))
    }

    /// 对字节计算 MD5 摘要（小写 hex）；仅用于校验和 / 兼容旧系统
    public static func md5(_ data: Data) -> String {
        hex(Array(Insecure.MD5.hash(data: data)))
    }

    private static let hexDigits: [UInt8] = Array("0123456789abcdef".utf8)

    /// 字节序列 → 小写十六进制（预分配缓冲，避免逐字节 String(format:)）
    private static func hex(_ bytes: [UInt8]) -> String {
        var output: [UInt8] = []
        output.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            output.append(hexDigits[Int(byte >> 4)])
            output.append(hexDigits[Int(byte & 0x0F)])
        }
        return String(decoding: output, as: UTF8.self)
    }
}
