import Foundation

public enum SensorCategory: String, CaseIterable, Codable, Identifiable {
    case battery = "Battery"
    case current = "Current"
    case fans = "Fans"
    case hardware = "Hardware"
    case power = "Power"
    case temperature = "Temperature"
    case voltage = "Voltage"

    public var id: String { rawValue }
}

public struct SensorReading: Codable, Identifiable, Hashable {
    public var description: String
    public var key: String
    public var value: String
    public var type: String

    public var id: String { "\(description)-\(key)-\(type)" }

    public init(description: String, key: String, value: String, type: String) {
        self.description = description
        self.key = key
        self.value = value
        self.type = type
    }
}

public struct RawSMCKey: Identifiable, Hashable {
    public var key: String
    public var dataType: String
    public var dataSize: UInt32
    public var bytes: [UInt8]

    public var id: String { key }
}

public struct SensorMapEntry: Hashable {
    var description: String
    var key: String
    var platform: String
}

public enum OutputFormat: String, CaseIterable {
    case ascii
    case table
    case json
    case influx
}
