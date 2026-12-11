import CommonCrypto
import Foundation

/// 与服务端不一致的签名算法（移植自 KMP 版 Signer.kt / life-798 Signer.java）
///
///   timeBucket = 10 * (nowMillis / 10000)      // 10 秒一档，再乘 10
///   tokenTail  = token 末 8 位（不足取全串）
///   uidTail    = uid   末 8 位（不足取全串）
///   sign       = md5( adId + timeBucket + tokenTail + uidTail + salt )
///
/// 只有 POST /acc/score/score-send 真正校验 sign；登录接口不校验。
enum Signer {
    static func sign(adId: String, token: String, uid: String) -> String? {
        let salt = AppConfig.signSalt
        guard !salt.isEmpty else { return nil }
        let bucket = 10 * (Int(Date().timeIntervalSince1970 * 1000) / 10000)
        let tokenTail = token.count >= 8 ? String(token.suffix(8)) : token
        let uidTail = uid.count >= 8 ? String(uid.suffix(8)) : uid
        return md5("\(adId)\(bucket)\(tokenTail)\(uidTail)\(salt)")
    }

    static func md5(_ text: String) -> String {
        let data = Data(text.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_MD5(buffer.baseAddress, CC_LONG(buffer.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
