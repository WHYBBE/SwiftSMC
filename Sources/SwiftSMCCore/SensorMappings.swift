import Foundation

enum SensorMappings {
    static func load(_ name: String) -> [SensorMapEntry] {
        guard let url = mappingURL(name), let text = try? String(contentsOf: url) else { return fallback(name) }
        return parse(text)
    }

    private static func mappingURL(_ name: String) -> URL? {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let candidates = [
            cwd.appendingPathComponent("iSMC/src/\(name).txt"),
            cwd.appendingPathComponent("src/\(name).txt"),
            URL(fileURLWithPath: "\(Bundle.main.bundlePath)/Contents/Resources/\(name).txt")
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private static func parse(_ text: String) -> [SensorMapEntry] {
        text.split(whereSeparator: \.isNewline).compactMap { rawLine in
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("//") else { return nil }
            let parts = line.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2 else { return nil }
            return SensorMapEntry(description: parts[0], key: parts[1], platform: parts.count > 2 ? parts[2] : "All")
        }
    }

    private static func fallback(_ name: String) -> [SensorMapEntry] {
        switch name {
        case "fans":
            return [
                SensorMapEntry(description: "Fan %d Current Speed", key: "F%dAc", platform: "All"),
                SensorMapEntry(description: "Fan %d Minimal Speed", key: "F%dMn", platform: "All"),
                SensorMapEntry(description: "Fan %d Maximum Speed", key: "F%dMx", platform: "All"),
                SensorMapEntry(description: "Fan %d Safe Speed", key: "F%dSf", platform: "All"),
                SensorMapEntry(description: "Fan %d Target Speed", key: "F%dTg", platform: "All")
            ]
        case "temp":
            return [
                SensorMapEntry(description: "CPU Core %", key: "TC%c", platform: "All"),
                SensorMapEntry(description: "CPU Proximity %", key: "TC%P", platform: "All"),
                SensorMapEntry(description: "GPU Proximity %", key: "TG%P", platform: "All"),
                SensorMapEntry(description: "Battery %", key: "TB%T", platform: "All")
            ]
        case "power":
            return [SensorMapEntry(description: "CPU Package", key: "PCPC", platform: "All"), SensorMapEntry(description: "System Total", key: "PSTR", platform: "All")]
        case "voltage":
            return [SensorMapEntry(description: "Battery", key: "VBAT", platform: "All")]
        case "current":
            return [SensorMapEntry(description: "Battery", key: "IBAT", platform: "All")]
        default:
            return []
        }
    }
}
