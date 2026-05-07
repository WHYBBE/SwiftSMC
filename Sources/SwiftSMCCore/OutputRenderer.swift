import Foundation

public enum OutputRenderer {
    public static func render(_ data: [SensorCategory: [SensorReading]], format: OutputFormat) -> String {
        switch format {
        case .ascii, .table:
            return SensorCategory.allCases.compactMap { category in
                guard let readings = data[category], !readings.isEmpty else { return nil }
                return table(title: category.rawValue, readings: readings)
            }.joined(separator: "\n")
        case .json:
            return json(data)
        case .influx:
            return SensorCategory.allCases.compactMap { category in
                guard let readings = data[category] else { return nil }
                return influx(category: category, readings: readings)
            }.joined()
        }
    }

    public static func render(_ category: SensorCategory, readings: [SensorReading], format: OutputFormat) -> String {
        switch format {
        case .ascii, .table:
            return table(title: category.rawValue, readings: readings)
        case .json:
            return json([category: readings])
        case .influx:
            return influx(category: category, readings: readings)
        }
    }

    private static func table(title: String, readings: [SensorReading]) -> String {
        guard !readings.isEmpty else { return "" }
        let headers = ["Description", "Key", "Value", "Type"]
        let rows = readings.map { [$0.description, $0.key, $0.value, $0.type] }
        let widths = (0..<4).map { index in
            max(headers[index].count, rows.map { $0[index].count }.max() ?? 0)
        }
        let border = "+" + widths.map { String(repeating: "-", count: $0 + 2) }.joined(separator: "+") + "+"
        func row(_ values: [String]) -> String {
            "| " + values.enumerated().map { index, value in value.padding(toLength: widths[index], withPad: " ", startingAt: 0) }.joined(separator: " | ") + " |"
        }
        var lines = [title, border, row(headers), border]
        lines.append(contentsOf: rows.map(row))
        lines.append(border)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func json(_ data: [SensorCategory: [SensorReading]]) -> String {
        var object: [String: [[String: Any]]] = [:]
        for category in SensorCategory.allCases {
            guard let readings = data[category] else { continue }
            object[category.rawValue] = readings.map { reading in
                var item: [String: Any] = [
                    "description": reading.description,
                    "key": reading.key,
                    "type": reading.type,
                    "value": reading.value
                ]
                if let parsed = parseQuantity(reading.value), isFloatType(reading.type) {
                    item["quantity"] = parsed.quantity
                    item["unit"] = parsed.unit
                }
                return item
            }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private static func influx(category: SensorCategory, readings: [SensorReading]) -> String {
        let timestamp = String(Int(Date().timeIntervalSince1970 * 1_000_000_000))
        return readings.compactMap { reading in
            let parsed = parseQuantity(reading.value)
            let value = parsed?.quantity.description ?? reading.value.split(separator: " ").first.map(String.init) ?? reading.value
            let unit = parsed?.unit.replacingOccurrences(of: "°", with: "").lowercased() ?? "none"
            return "\(escape(convert(reading.description))),sensortype=\(escape(convert(category.rawValue))),unit=\(escape(unit)),key=\(escape(convert(reading.key))) \(value) \(timestamp)\n"
        }.joined()
    }

    private static func parseQuantity(_ value: String) -> (quantity: Double, unit: String)? {
        let parts = value.split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2, let quantity = Double(parts[0]) else { return nil }
        return (quantity, parts[1])
    }

    private static func isFloatType(_ type: String) -> Bool {
        !(type == "ui8" || type == "ui16" || type == "ui32" || type == "flag" || type == "sysctl" || type == "platform")
    }

    private static func convert(_ value: String) -> String {
        value.replacingOccurrences(of: " ", with: "_").lowercased()
    }

    private static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "=", with: "\\=")
            .replacingOccurrences(of: " ", with: "\\ ")
    }
}
