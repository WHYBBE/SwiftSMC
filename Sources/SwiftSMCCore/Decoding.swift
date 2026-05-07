import CSMCBridge
import Foundation

enum SMCDecoder {
    private struct FPConv {
        var divisor: Float
        var signed: Bool = false
    }

    private static let fpTypes: [String: FPConv] = [
        "fp1f": FPConv(divisor: 32768), "fp2e": FPConv(divisor: 16384),
        "fp3d": FPConv(divisor: 8192), "fp4c": FPConv(divisor: 4096),
        "fp5b": FPConv(divisor: 2048), "fp6a": FPConv(divisor: 1024),
        "fp79": FPConv(divisor: 512), "fp88": FPConv(divisor: 256),
        "fpa6": FPConv(divisor: 64), "fpc4": FPConv(divisor: 16),
        "fpe2": FPConv(divisor: 4),
        "sp1e": FPConv(divisor: 16384, signed: true), "sp2d": FPConv(divisor: 8192, signed: true),
        "sp3c": FPConv(divisor: 4096, signed: true), "sp4b": FPConv(divisor: 2048, signed: true),
        "sp5a": FPConv(divisor: 1024, signed: true), "sp69": FPConv(divisor: 512, signed: true),
        "sp78": FPConv(divisor: 256, signed: true), "sp87": FPConv(divisor: 128, signed: true),
        "sp96": FPConv(divisor: 64, signed: true), "spa5": FPConv(divisor: 32, signed: true),
        "spb4": FPConv(divisor: 16, signed: true), "spf0": FPConv(divisor: 1, signed: true)
    ]

    static func float(_ value: CSMCValue, key: String) -> (Float, String)? {
        let type = SMCClient.dataTypeString(value)
        let bytes = SMCClient.bytes(value)
        if type == "flt", key == "Ta0P", bytes.count >= 2 {
            return fpFloat("sp78", bytes).map { ($0, type) }
        }
        switch type {
        case "ui8", "ui16", "ui32", "hex_":
            return (Float(SMCClient.uint32(from: bytes, size: value.dataSize)), type)
        case "flt":
            guard let number = fltFloat(bytes), number.isFinite else { return nil }
            return (number, type)
        case "ioft":
            return ioftFloat(bytes).map { ($0, type) }
        default:
            return fpFloat(type, bytes).map { ($0, type) }
        }
    }

    static func uint32(_ value: CSMCValue) -> (UInt32, String)? {
        let type = SMCClient.dataTypeString(value)
        guard ["ui8", "ui16", "ui32", "hex_"].contains(type) else { return nil }
        return (SMCClient.uint32(from: SMCClient.bytes(value), size: value.dataSize), type)
    }

    static func bool(_ value: CSMCValue) -> (Bool, String)? {
        let type = SMCClient.dataTypeString(value)
        guard type == "flag" else { return nil }
        return (SMCClient.uint32(from: SMCClient.bytes(value), size: value.dataSize) == 1, type)
    }

    public static func decodeRaw(dataType: String, bytes: [UInt8], size: UInt32) -> String {
        guard size > 0 else { return "" }
        switch dataType {
        case "ui8", "ui16", "ui32", "hex_":
            return String(SMCClient.uint32(from: bytes, size: size))
        case "si8":
            return bytes.first.map { String(Int(Int8(bitPattern: $0))) } ?? ""
        case "si16":
            guard bytes.count >= 2 else { return "" }
            let raw = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
            return String(Int(Int16(bitPattern: raw)))
        case "si32":
            guard bytes.count >= 4 else { return "" }
            let raw = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
            return String(Int32(bitPattern: raw))
        case "flag":
            return String(SMCClient.uint32(from: bytes, size: size) == 1)
        case "pwm":
            guard bytes.count >= 2 else { return "" }
            let raw = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
            return String(format: "%.1f%%", Float(raw) * 100.0 / 65536.0)
        case "flt":
            return fltFloat(bytes).map { String(format: "%g", $0) } ?? ""
        case "ioft":
            return ioftFloat(bytes).map { String(format: "%g", $0) } ?? ""
        default:
            return fpFloat(dataType, bytes).map { String(format: "%g", $0) } ?? ""
        }
    }

    private static func fpFloat(_ type: String, _ bytes: [UInt8]) -> Float? {
        guard let conv = fpTypes[type], bytes.count >= 2 else { return nil }
        let raw = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
        if conv.signed {
            return Float(Int16(bitPattern: raw)) / conv.divisor
        }
        return Float(raw) / conv.divisor
    }

    private static func fltFloat(_ bytes: [UInt8]) -> Float? {
        guard bytes.count >= 4 else { return nil }
        let raw = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
        return Float(bitPattern: raw)
    }

    private static func ioftFloat(_ bytes: [UInt8]) -> Float? {
        guard bytes.count >= 8 else { return nil }
        var raw: UInt64 = 0
        for index in 0..<8 {
            raw |= UInt64(bytes[index]) << UInt64(index * 8)
        }
        return Float(raw) / 65536.0
    }
}
