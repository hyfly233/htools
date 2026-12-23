//
//  JwtDecoderTests.swift
//  HLogicTests
//
//  Created by fly hy on 8/5/26.
//

import XCTest
@testable import HLogic

/// JWT 解码逻辑测试
final class JwtDecoderTests: XCTestCase {
    /// 构造 JWT 的辅助：header.payload.signature（base64url）
    private func makeJWT(header: String, payload: String, signature: String = "sig") -> String {
        func b64url(_ json: String) -> String {
            Data(json.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        return "\(b64url(header)).\(b64url(payload)).\(signature)"
    }

    /// 标准 JWT：三段解码
    func testDecodeValidJWT() throws {
        let jwt = makeJWT(
            header: #"{"alg":"HS256","typ":"JWT"}"#,
            payload: #"{"sub":"1234567890","name":"John Doe","iat":1516239022}"#
        )
        let decoded = try JwtDecoder.decode(jwt)
        XCTAssertEqual(decoded.algorithm, "HS256")
        XCTAssertEqual(decoded.header["typ"] as? String, "JWT")
        XCTAssertEqual(decoded.payload["sub"] as? String, "1234567890")
        XCTAssertEqual(decoded.payload["name"] as? String, "John Doe")
        XCTAssertEqual(decoded.payload["iat"] as? Int, 1_516_239_022)
    }

    /// 三段结构校验：不足三段抛错
    func testInvalidStructure() throws {
        XCTAssertThrowsError(try JwtDecoder.decode("header.payload"))
        XCTAssertThrowsError(try JwtDecoder.decode(""))
    }

    /// header 非合法 JSON 抛错
    func testInvalidHeaderJSON() throws {
        let jwt = makeJWT(header: "not-json", payload: #"{"a":1}"#)
        XCTAssertThrowsError(try JwtDecoder.decode(jwt))
    }

    /// payload 非合法 JSON 抛错
    func testInvalidPayloadJSON() throws {
        let jwt = makeJWT(header: #"{"alg":"none"}"#, payload: "not-json")
        XCTAssertThrowsError(try JwtDecoder.decode(jwt))
    }

    /// exp 过期时间提取（若有）
    func testExpiration() throws {
        let jwt = makeJWT(
            header: #"{"alg":"HS256"}"#,
            payload: #"{"exp":1752710400,"sub":"u1"}"#
        )
        let decoded = try JwtDecoder.decode(jwt)
        XCTAssertEqual(decoded.expirationTimestamp, 1_752_710_400)
    }

    /// 无 exp 时返回 nil
    func testNoExpiration() throws {
        let jwt = makeJWT(header: #"{"alg":"HS256"}"#, payload: #"{"sub":"u1"}"#)
        let decoded = try JwtDecoder.decode(jwt)
        XCTAssertNil(decoded.expirationTimestamp)
    }

    /// exp 为布尔值时不得当作数字时间戳
    func testBooleanExpIgnored() throws {
        let jwt = makeJWT(header: #"{"alg":"HS256"}"#, payload: #"{"exp":true}"#)
        let decoded = try JwtDecoder.decode(jwt)
        XCTAssertNil(decoded.expirationTimestamp)
    }

    /// 签名段非法 base64url 时报错，空签名仍允许
    func testInvalidSignatureSegmentThrows() throws {
        let header = Data(#"{"alg":"none"}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        let payload = Data(#"{"a":1}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        XCTAssertThrowsError(try JwtDecoder.decode("\(header).\(payload).!!!"))
        XCTAssertNoThrow(try JwtDecoder.decode("\(header).\(payload)."))
    }

    /// 单段 JSON 嵌套过深时返回错误
    func testDeepHeaderJSONRejected() throws {
        let deepHeader = String(repeating: "[", count: 200) + String(repeating: "]", count: 200)
        let jwt = makeJWT(header: #"{"x":\#(deepHeader)}"#, payload: #"{"a":1}"#)
        XCTAssertThrowsError(try JwtDecoder.decode(jwt))
    }
}
