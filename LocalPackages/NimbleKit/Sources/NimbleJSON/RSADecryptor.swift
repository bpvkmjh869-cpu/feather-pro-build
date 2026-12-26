//
//  RSADecryptor.swift (NimbleKit/NimbleJSON)
//

import Foundation
import Security

final class RSADecryptor: @unchecked Sendable {
    static let shared = RSADecryptor()

    private static let privateKeyPEM: String = {
        return """
-----BEGIN PRIVATE KEY-----
MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcw00SjAgEAAoIBAQClzR4c47lCuelb
oHQzqDoDHixxeryAbx0zFxLtxdmFJfm+ljOojcwsXDvX69UXA6UdCUzQDFQxVFU+
nTdQdq3P3OD8/OlrrBeeurdFl8R4k6FbZtpzk10S72SmyLsrIiOBM76uVFRRKkNm
dFVLvwCmiBrQVuj6eoJijkRQ8luBEPz3vRBSgIJ6Iim4h8RHZ18NoDZJP5KAPfC3
a2FQyEF2nmx6Bf5xscDj2OfgHx2XI2gl28wNY26y/iWKAymPwmO28WKbHiQMLN4y
kVGZnCOwOn8jAJWwUK2KPhAiTQF8DwOraLEFOYQctPovd8oa3rP+UZZfIr/h/5Rd
6ye7uFLpAgMBAAECggEAH7ZO1ym7SobymmLjNuorRmNkDsRx/4LBK/9y0GWySCRO
U2S5NrkAX0+45oCl/kPlNduMhJKHG/RMZbB+XvaEIijWI61gHAcLcYG3AimYG5Pp
HelbSRXbjH6bWscz/XkHH3Q9OWzJv8h8ocEIe3dp8XBA6K5m21nJTH53lJ/2XoYJ
Xi5UqBqBM0BLqJfxjD0DK1PuqWUtKcOHC/zpYFIEEzBsF0z169j/iQP9O0aJQEJg
pDidXTlNycy+e1krCJmOhXIdB1V1ErM/ny5D1FRtXUdm7hbvudmUqm8bgsQE6PyY
Ta1LuNFCMmUlRZApZtdz3Elq5V54+9lFn5WBabocDQKBgQDZsM6lDu/xltCUkk4X
4lac/NVG/tR3LJZRqh/8FhNTIBF4eRaYj6zlKMwrr+7UnxKegYUgi7mjmkx6LK2B
zkHd/iRc21Fzz5RsECcGnDp7dDWFdfD1OGpC7iMPSgIxaLFiBkCY4z62aOto91+G
yPgoCkqccg1bndHQFNKGjlIoDwKBgQDC+qNJahlpvg6t527prhDKZCLa7CZkmuVX
yURXlQdj6HYimABtE1y1nxSIFY/fnKPlLhsLNgtaVwi0p7OCwSSOUeCZJueJPw9h
ueS/eCh//LFr2ZXj43C6yhowAPaypXCZKgPlmrhEBMw1Z3JJlvP9sXavcs38fc6G
h6YOwuydhwKBgQC6dsAKkijk/xHasRdDThRyk/77uPu0uPRpLxgGjcIvyaAtWUsJ
kse94pxAL4qbhUYljzvBDO4OPPSVEf/s2AeDZ1UuVI4IbR3tEkjbWKafaIMPtl6X
LaOXgPN2/SWzvMFz/XcHfl8RT/2VA49HnI0zft059FeMyjoVykAqEW498QKBgD5Z
Ya/PQtMimJUZxcjqBaqCvPaev2Q6eA5LaRRMrrFPG7/SNYirwWC+vxUJOBm8gFiA
FtvN63F3FWyXl/q/Ao6UNisjWrTzulp41GI57VGIH8AqMxlNmLXSfO9Oz5Su/MOt
wNNCV5xAoICPVOedYuaEQjy2jJIqNMmmRP7BbGKvAoGAH+F3vw+KH4fpdEZ5pEK0
Io8MxpMvbRx6otaJfkj6yCtIi7aB+QEHBwd7rF6R+kxd8ZAvQGlzIqHpO0021LWP
qb0VC0hUA9IA5Cc5WG1YBPDItx2poe1Inlze1I9zz+s3UsCCPPRfd1B4m9ZOKixz
p8hiQeeGzKvkqXRuNq7e0IQ=
-----END PRIVATE KEY-----
"""
    }()

    private let privateKey: SecKey? = {
        guard let key = RSADecryptor.loadPrivateKey(fromPEM: RSADecryptor.privateKeyPEM) else { return nil }
        return key
    }()

    func decryptAppstoreV1(_ base64Cipher: String) -> Data? {
        guard let key = privateKey else { return nil }
        let sanitized = base64Cipher.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: "\r", with: "")
        guard let cipherData = Data(base64Encoded: sanitized, options: [.ignoreUnknownCharacters]) else { return nil }
        let blockSize = 256
        var offset = 0
        var plain = Data()
        while offset < cipherData.count {
            let chunkLen = min(blockSize, cipherData.count - offset)
            let chunk = cipherData.subdata(in: offset..<(offset + chunkLen))
            offset += chunkLen
            guard let dec = RSADecryptor.decryptBlockPKCS1(cipher: chunk, with: key) else { return nil }
            plain.append(dec)
        }
        return plain
    }

    private static func loadPrivateKey(fromPEM pem: String) -> SecKey? {
        let lines = pem.components(separatedBy: "\n").filter { !$0.hasPrefix("-----BEGIN") && !$0.hasPrefix("-----END") && !$0.isEmpty }
        let base64 = lines.joined()
        guard let der = Data(base64Encoded: base64) else { return nil }
        // 尝试以 PKCS#1 方式直接创建
        let options: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 2048
        ]
        if let key = SecKeyCreateWithData(der as CFData, options as CFDictionary, nil) {
            return key
        }
        // 无法创建则返回 nil（避免依赖 SecItemImport 以提升跨平台可用性）
        return nil
    }

    private static func decryptBlockPKCS1(cipher: Data, with key: SecKey) -> Data? {
        let algorithm = SecKeyAlgorithm.rsaEncryptionPKCS1
        guard SecKeyIsAlgorithmSupported(key, .decrypt, algorithm) else { return nil }
        var error: Unmanaged<CFError>?
        guard let out = SecKeyCreateDecryptedData(key, algorithm, cipher as CFData, &error) as Data? else {
            return nil
        }
        return out
    }
}


