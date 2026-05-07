import CSMCBridge
import Foundation

enum SMCError: Error, CustomStringConvertible {
    case openFailed(kern_return_t)
    case readFailed(String)

    var description: String {
        switch self {
        case .openFailed(let code):
            return "unable to open Apple SMC: return code \(code)"
        case .readFailed(let key):
            return "unable to read SMC key \(key)"
        }
    }
}

final class SMCClient {
    private var connection = io_connect_t()

    init() throws {
        let result = csmc_open(&connection)
        guard result == KERN_SUCCESS else { throw SMCError.openFailed(result) }
    }

    deinit {
        if connection != 0 {
            csmc_close(connection)
        }
    }

    func read(_ key: String) throws -> CSMCValue {
        var value = CSMCValue()
        let result = key.withCString { csmc_read_key(connection, $0, &value) }
        guard result == KERN_SUCCESS, value.dataSize > 0 else { throw SMCError.readFailed(key) }
        return value
    }

    func rawKeys() -> [RawSMCKey] {
        guard let countValue = try? read("#KEY") else { return [] }
        let total = min(Int(Self.uint32(from: countValue.bytes, size: countValue.dataSize)), 4096)
        var keys: [RawSMCKey] = []
        keys.reserveCapacity(total)

        for index in 0..<total {
            var input = CSMCKeyData()
            var output = CSMCKeyData()
            input.data8 = 8
            input.data32 = UInt32(index)
            guard csmc_call(connection, 2, &input, &output) == KERN_SUCCESS else { continue }
            let key = Self.keyString(output.key)
            guard let value = try? read(key) else { continue }
            keys.append(RawSMCKey(key: key, dataType: Self.dataTypeString(value), dataSize: value.dataSize, bytes: Self.bytes(value)))
        }
        return keys
    }

    static func dataTypeString(_ value: CSMCValue) -> String {
        withUnsafeBytes(of: value.dataType) { rawBuffer in
            let bytes = rawBuffer.prefix(4).filter { $0 != 0 && $0 != 32 }
            return String(bytes: bytes, encoding: .ascii) ?? ""
        }
    }

    static func bytes(_ value: CSMCValue) -> [UInt8] {
        withUnsafeBytes(of: value.bytes) { rawBuffer in
            Array(rawBuffer.prefix(Int(min(value.dataSize, UInt32(CSMC_MAX_DATA_SIZE)))))
        }
    }

    static func uint32(from bytesTuple: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8), size: UInt32) -> UInt32 {
        withUnsafeBytes(of: bytesTuple) { rawBuffer in
            uint32(from: Array(rawBuffer), size: size)
        }
    }

    static func uint32(from bytes: [UInt8], size: UInt32) -> UInt32 {
        let count = min(Int(size), 4, bytes.count)
        var total: UInt32 = 0
        for index in 0..<count {
            total += UInt32(bytes[index]) << UInt32((count - 1 - index) * 8)
        }
        return total
    }

    static func keyString(_ key: UInt32) -> String {
        let bytes = [UInt8((key >> 24) & 0xff), UInt8((key >> 16) & 0xff), UInt8((key >> 8) & 0xff), UInt8(key & 0xff)]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}
