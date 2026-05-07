import CSMCBridge
import Foundation

public final class SensorService {
    public init() {}

    public func readings(for category: SensorCategory) -> [SensorReading] {
        switch category {
        case .battery: return batteryReadings()
        case .current: return merge(smcGeneric(name: "current", unit: "A"), hidReadings(csmc_hid_currents(), unit: "A"))
        case .fans: return fanReadings()
        case .hardware: return HardwareInfo.readings()
        case .power: return smcGeneric(name: "power", unit: "W")
        case .temperature: return merge(smcGeneric(name: "temp", unit: "°C"), hidReadings(csmc_hid_thermals(), unit: "°C"))
        case .voltage: return merge(smcGeneric(name: "voltage", unit: "V"), hidReadings(csmc_hid_voltages(), unit: "V"))
        }
    }

    public func allReadings(includeHardware: Bool = false) -> [SensorCategory: [SensorReading]] {
        var result: [SensorCategory: [SensorReading]] = [:]
        for category in SensorCategory.allCases where includeHardware || category != .hardware {
            result[category] = readings(for: category)
        }
        return result
    }

    public func rawKeys() -> [RawSMCKey] {
        guard let client = try? SMCClient() else { return [] }
        return client.rawKeys().sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
    }

    public func rawLines() -> [String] {
        rawKeys().map { key in
            let byteString = key.bytes.prefix(Int(key.dataSize)).map { String(format: "%02x", $0) }.joined(separator: " ")
            let decoded = SMCDecoder.decodeRaw(dataType: key.dataType, bytes: key.bytes, size: key.dataSize)
            if decoded.isEmpty {
                return String(format: "  %@  [%-4@]  (bytes %@)", key.key, key.dataType, byteString)
            }
            return String(format: "  %@  [%-4@]  %@ (bytes %@)", key.key, key.dataType, decoded, byteString)
        }
    }

    private func batteryReadings() -> [SensorReading] {
        guard let client = try? SMCClient() else { return [] }
        var readings: [SensorReading] = []
        if let value = try? client.read("BNum"), let decoded = SMCDecoder.uint32(value) {
            readings.append(SensorReading(description: "Battery Count", key: "BNum", value: String(decoded.0), type: decoded.1))
        }
        if let value = try? client.read("BSIn"), let decoded = SMCDecoder.uint32(value) {
            readings.append(SensorReading(description: "Battery Info", key: "BSIn", value: String(decoded.0), type: decoded.1))
        }
        if let value = try? client.read("BATP"), let decoded = SMCDecoder.bool(value) {
            readings.append(SensorReading(description: "Battery Power", key: "BATP", value: String(decoded.0), type: decoded.1))
        }
        return readings.sortedNatural()
    }

    private func fanReadings() -> [SensorReading] {
        guard let client = try? SMCClient() else { return [] }
        var readings: [SensorReading] = []
        let count: UInt32
        if let value = try? client.read("FNum"), let decoded = SMCDecoder.uint32(value) {
            count = min(decoded.0, 32)
            readings.append(SensorReading(description: "Fan Count", key: "FNum", value: String(count), type: decoded.1))
        } else {
            count = 0
        }
        let mappings = SensorMappings.load("fans")
        for fan in 0..<Int(count) {
            for mapping in mappings {
                let key = mapping.key.replacingOccurrences(of: "%d", with: String(fan))
                let description = mapping.description.replacingOccurrences(of: "%d", with: String(fan + 1))
                guard let value = try? client.read(key), let decoded = SMCDecoder.float(value, key: key), isValid(decoded.0, unit: "rpm") else { continue }
                readings.append(SensorReading(description: description, key: key, value: String(format: "%.0f rpm", decoded.0), type: decoded.1))
            }
        }
        return readings.sortedNatural()
    }

    private func smcGeneric(name: String, unit: String) -> [SensorReading] {
        guard let client = try? SMCClient() else { return [] }
        let family = HardwareInfo.family()
        var readings: [SensorReading] = []
        for mapping in SensorMappings.load(name) where platformMatches(mapping.platform, family: family) {
            if mapping.key.contains("%") {
                for index in 0..<10 {
                    let key = mapping.key.replacingOccurrences(of: "%", with: String(index))
                    let description = mapping.description.replacingOccurrences(of: "%", with: String(index + 1))
                    appendGeneric(client: client, readings: &readings, key: key, description: description, unit: unit)
                }
            } else {
                appendGeneric(client: client, readings: &readings, key: mapping.key, description: mapping.description, unit: unit)
            }
        }
        return readings.sortedNatural()
    }

    private func appendGeneric(client: SMCClient, readings: inout [SensorReading], key: String, description: String, unit: String) {
        guard let value = try? client.read(key), let decoded = SMCDecoder.float(value, key: key), isValid(decoded.0, unit: unit) else { return }
        readings.append(SensorReading(description: description, key: key, value: String(format: "%g %@", decoded.0, unit), type: decoded.1))
    }

    private func hidReadings(_ pointer: UnsafeMutablePointer<CChar>?, unit: String) -> [SensorReading] {
        guard let pointer else { return [] }
        defer { csmc_free(pointer) }
        let text = String(cString: pointer)
        return text.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let value = Float(parts[1]), value >= 0.005 else { return nil }
            let name = parts[0]
            let key = name.split(separator: " ").last.map(String.init) ?? ""
            return SensorReading(description: name, key: key, value: String(format: "%g %@", value, unit), type: "hid")
        }.sortedNatural()
    }

    private func merge(_ left: [SensorReading], _ right: [SensorReading]) -> [SensorReading] {
        var byDescription: [String: SensorReading] = [:]
        for reading in left { byDescription[reading.description] = reading }
        for reading in right { byDescription[reading.description] = reading }
        return Array(byDescription.values).sortedNatural()
    }

    private func platformMatches(_ platform: String, family: String) -> Bool {
        platform.isEmpty || platform == "All" || platform == family || (platform == "Apple" && (family.hasPrefix("M") || family.hasPrefix("A") || family == "Apple"))
    }

    private func isValid(_ value: Float, unit: String) -> Bool {
        guard value >= 0.005 else { return false }
        if unit == "°C" && value < 10.0 { return false }
        return true
    }
}

extension Array where Element == SensorReading {
    func sortedNatural() -> [SensorReading] {
        sorted { $0.description.localizedStandardCompare($1.description) == .orderedAscending }
    }
}
