import CryptoKit
import Foundation

/// Anyone within radio range can reach the Mac, so a watch has to be let in once, and
/// every message after that is signed.
///
/// To pair, both make a key together (Curve25519) and show a code worked out from it. The
/// codes only match if nobody sits in between. The watch promises its key before it has seen
/// the Mac's, so nobody can try keys until the codes happen to agree. Each connection then
/// signs with a key of its own, and counts, so old messages cannot be played again.
public enum Air {
    public static let service = "7D1C6B52-3E0B-4B8E-9C1A-5A1F0E7C2D10"
    public static let toMac = "7D1C6B52-3E0B-4B8E-9C1A-5A1F0E7C2D11"
    public static let toWatch = "7D1C6B52-3E0B-4B8E-9C1A-5A1F0E7C2D12"

    /// Bluetooth may cut a long message into pieces that say where they belong.
    public static func joined(_ pieces: [(offset: Int, data: Data)]) -> [Data] {
        pieces.reduce(into: []) { whole, piece in
            if piece.offset > 0, let last = whole.last, last.count == piece.offset { whole[whole.count - 1] = last + piece.data } else { whole.append(piece.data) }
        }
    }
}

private enum Kind { static let sealed: UInt8 = 1, hello: UInt8 = 0x10, promise: UInt8 = 0x11, reveal: UInt8 = 0x12, unknown: UInt8 = 0x20, key: UInt8 = 0x21, ready: UInt8 = 0x22, refused: UInt8 = 0x23 }

private func chance(_ count: Int) -> Data { Data((0..<count).map { _ in UInt8.random(in: .min ... .max) }) }
private func sessionKey(_ shared: Data, _ watch: Data, _ mac: Data) -> SymmetricKey {
    HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: shared), salt: watch + mac, info: Data("air pointer session".utf8), outputByteCount: 32)
}

/// What both sides know once they have met: the lasting key, and the code to compare.
private struct Meeting {
    let shared: Data, code: String
    init?(mine: Curve25519.KeyAgreement.PrivateKey, theirs: Data, transcript: Data) {
        guard let key = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: theirs),
              let secret = try? mine.sharedSecretFromKeyAgreement(with: key) else { return nil }
        func derive(_ use: String, _ count: Int) -> Data {
            secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: transcript, sharedInfo: Data(use.utf8), outputByteCount: count).withUnsafeBytes { Data($0) }
        }
        shared = derive("air pointer key", 32)
        let n = derive("air pointer code", 8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) } % 1_000_000
        let digits = String(repeating: "0", count: 6 - String(n).count) + String(n)
        code = digits.prefix(3) + " " + digits.suffix(3)
    }
}

/// The watch's side. Feed it what arrives, and send what it returns.
public struct WatchEnd {
    public enum State: Equatable { case waiting, comparing(code: String), ready, refused }
    public private(set) var state = State.waiting
    /// Set once the Mac let this watch in. Keep it, with the id.
    public private(set) var shared: Data?
    public let id: Data

    private let mine = Curve25519.KeyAgreement.PrivateKey(), secret = chance(16)
    private var nonce = Data(), met: Meeting?, key: SymmetricKey?, count: UInt32 = 0

    public init(id: Data? = nil, shared: Data? = nil) { (self.id, self.shared) = (id ?? chance(16), shared) }

    /// The first thing to send on every connection.
    public mutating func hello() -> Data {
        (state, nonce, key, count, met) = (.waiting, chance(16), nil, 0, nil)
        return Data([Kind.hello]) + id + nonce
    }

    public mutating func receive(_ data: Data) -> Data? {
        let data = Data(data)
        switch (data.first, data.count) {
        case (Kind.unknown, 1):
            // A key it has is kept until there is a new one, or any stranger could make it forget.
            return Data([Kind.promise]) + Data(SHA256.hash(data: mine.publicKey.rawRepresentation + secret))
        case (Kind.key, 33):
            let theirs = Data(data.dropFirst()), own = mine.publicKey.rawRepresentation
            guard met == nil, let m = Meeting(mine: mine, theirs: theirs, transcript: own + secret + theirs + id) else { return nil }
            met = m
            state = .comparing(code: m.code)
            return Data([Kind.reveal]) + own + secret
        case (Kind.ready, 17):
            if let met { shared = met.shared }
            guard let shared else { return nil }
            key = sessionKey(shared, nonce, Data(data.dropFirst()))
            state = .ready
        case (Kind.refused, 1): state = .refused
        default: break
        }
        return nil
    }

    /// Under 20 bytes, which any Bluetooth connection carries in one go.
    public mutating func seal(_ message: Message) -> Data? {
        guard let key else { return nil }
        count += 1
        let body = Data([Kind.sealed]) + withUnsafeBytes(of: count.littleEndian) { Data($0) } + message.bytes
        return body + Data(HMAC<SHA256>.authenticationCode(for: body, using: key)).prefix(8)
    }
}

/// The Mac's side.
public struct MacEnd {
    public enum Event: Equatable {
        case reply(Data)
        /// Ask the person whether the watch shows this code, then call `answer`.
        case compare(code: String)
        case ready
        case message(Message)
    }

    /// What to send a watch that was turned away.
    public static let refusal = Data([Kind.refused])

    private let known: (Data) -> Data?
    private let mine = Curve25519.KeyAgreement.PrivateKey()
    private var id = Data(), nonce = Data(), promise: Data?, met: Meeting?, key: SymmetricKey?, count: UInt32 = 0

    /// known: the kept key for a watch that was let in before.
    public init(known: @escaping (Data) -> Data?) { self.known = known }

    public mutating func receive(_ data: Data) -> [Event] {
        let data = Data(data)
        switch (data.first, data.count) {
        case (Kind.hello, 33):
            (id, nonce) = (Data(data[1..<17]), Data(data[17..<33]))
            (promise, met, key, count) = (nil, nil, nil, 0)
            guard let shared = known(id) else { return [.reply(Data([Kind.unknown]))] }
            return begin(shared)
        case (Kind.promise, 33):
            guard !id.isEmpty, promise == nil, key == nil else { return [] }
            promise = Data(data.dropFirst())
            return [.reply(Data([Kind.key]) + mine.publicKey.rawRepresentation)]
        case (Kind.reveal, 49):
            let theirs = Data(data[1..<33]), secret = Data(data[33..<49])
            guard met == nil, let promise, promise == Data(SHA256.hash(data: theirs + secret)),
                  let m = Meeting(mine: mine, theirs: theirs, transcript: theirs + secret + mine.publicKey.rawRepresentation + id) else { return [.reply(Data([Kind.refused]))] }
            met = m
            return [.compare(code: m.code)]
        case (Kind.sealed, 14...):
            guard let key else { return [] }
            let body = data.dropLast(8)
            guard Data(HMAC<SHA256>.authenticationCode(for: body, using: key)).prefix(8) == data.suffix(8) else { return [] }
            let n = body[1..<5].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            guard n > count, let message = Message(bytes: Data(body.dropFirst(5))) else { return [] }
            count = n
            return [.message(message)]
        default: return []
        }
    }

    /// Returns the id and key to keep if the watch was let in.
    public mutating func answer(_ isSame: Bool) -> (keep: (id: Data, shared: Data)?, events: [Event]) {
        guard isSame, let met else {
            met = nil
            return (nil, [.reply(Data([Kind.refused]))])
        }
        return ((id, met.shared), begin(met.shared))
    }

    private mutating func begin(_ shared: Data) -> [Event] {
        let own = chance(16)
        key = sessionKey(shared, nonce, own)
        count = 0
        return [.reply(Data([Kind.ready]) + own), .ready]
    }
}
