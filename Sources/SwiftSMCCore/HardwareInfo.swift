import Foundation

enum HardwareInfo {
    struct Product {
        var name: String
        var family: String
        var cpu: String
        var year: Int
    }

    static func readings() -> [SensorReading] {
        var readings: [SensorReading] = []
        let model = sysctlString("hw.model")
        if !model.isEmpty {
            readings.append(SensorReading(description: "Model Identifier", key: "hw.model", value: model, type: "sysctl"))
        }
        if let product = products[model] {
            readings.append(SensorReading(description: "Mac Model", key: "hw.model", value: product.name, type: "platform"))
            readings.append(SensorReading(description: "Platform Family", key: "hw.family", value: product.family, type: "platform"))
            readings.append(SensorReading(description: "CPU", key: "hw.cpu", value: product.cpu, type: "platform"))
            readings.append(SensorReading(description: "Year", key: "hw.year", value: String(product.year), type: "platform"))
        }
        addInt("CPU Physical Cores", "hw.physicalcpu", to: &readings)
        addInt("CPU Logical Cores", "hw.logicalcpu", to: &readings)
        for index in 0..<8 {
            let name = sysctlString("hw.perflevel\(index).name")
            guard !name.isEmpty else { continue }
            let cores = sysctlInt("hw.perflevel\(index).physicalcpu")
            if cores > 0 {
                readings.append(SensorReading(description: "\(name) CPU Cores", key: "hw.perflevel\(index).physicalcpu", value: String(cores), type: "sysctl"))
            }
        }
        return readings.sortedNatural()
    }

    static func family() -> String {
        let model = sysctlString("hw.model")
        if let product = products[model] { return product.family }
        #if arch(arm64)
        return "Apple"
        #else
        return "Intel"
        #endif
    }

    private static func addInt(_ description: String, _ key: String, to readings: inout [SensorReading]) {
        let value = sysctlInt(key)
        if value > 0 {
            readings.append(SensorReading(description: description, key: key, value: String(value), type: "sysctl"))
        }
    }

    private static func sysctlString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "" }
        return String(cString: buffer)
    }

    private static func sysctlInt(_ name: String) -> Int {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return 0 }
        return Int(value)
    }

    private static let products: [String: Product] = [
        "Macmini9,1": Product(name: "Mac mini (M1)", family: "M1", cpu: "M1", year: 2020),
        "Mac14,3": Product(name: "Mac mini (M2)", family: "M2", cpu: "M2", year: 2023),
        "Mac14,12": Product(name: "Mac mini (M2 Pro)", family: "M2", cpu: "M2 Pro", year: 2023),
        "Mac16,10": Product(name: "Mac mini (M4)", family: "M4", cpu: "M4", year: 2024),
        "Mac16,11": Product(name: "Mac mini (M4 Pro)", family: "M4", cpu: "M4 Pro", year: 2024),
        "Mac13,1": Product(name: "Mac Studio (M1 Max)", family: "M1", cpu: "M1 Max", year: 2022),
        "Mac13,2": Product(name: "Mac Studio (M1 Ultra)", family: "M1", cpu: "M1 Ultra", year: 2022),
        "Mac14,13": Product(name: "Mac Studio (M2 Max)", family: "M2", cpu: "M2 Max", year: 2023),
        "Mac14,14": Product(name: "Mac Studio (M2 Ultra)", family: "M2", cpu: "M2 Ultra", year: 2023),
        "Mac15,14": Product(name: "Mac Studio (M3 Ultra)", family: "M3", cpu: "M3 Ultra", year: 2025),
        "Mac16,9": Product(name: "Mac Studio (M4 Max)", family: "M4", cpu: "M4 Max", year: 2025),
        "MacBookAir10,1": Product(name: "MacBook Air 13 (M1)", family: "M1", cpu: "M1", year: 2020),
        "Mac14,2": Product(name: "MacBook Air 13 (M2)", family: "M2", cpu: "M2", year: 2022),
        "Mac14,15": Product(name: "MacBook Air 15 (M2)", family: "M2", cpu: "M2", year: 2023),
        "Mac15,12": Product(name: "MacBook Air 13 (M3)", family: "M3", cpu: "M3", year: 2024),
        "Mac15,13": Product(name: "MacBook Air 15 (M3)", family: "M3", cpu: "M3", year: 2024),
        "Mac16,12": Product(name: "MacBook Air 13 (M4)", family: "M4", cpu: "M4", year: 2025),
        "Mac16,13": Product(name: "MacBook Air 15 (M4)", family: "M4", cpu: "M4", year: 2025),
        "Mac17,3": Product(name: "MacBook Air 13 (M5)", family: "M5", cpu: "M5", year: 2026),
        "Mac17,4": Product(name: "MacBook Air 15 (M5)", family: "M5", cpu: "M5", year: 2026),
        "MacBookPro17,1": Product(name: "MacBook Pro 13 (M1)", family: "M1", cpu: "M1", year: 2020),
        "MacBookPro18,1": Product(name: "MacBook Pro 16 (M1 Pro)", family: "M1", cpu: "M1 Pro", year: 2021),
        "MacBookPro18,2": Product(name: "MacBook Pro 16 (M1 Max)", family: "M1", cpu: "M1 Max", year: 2021),
        "MacBookPro18,3": Product(name: "MacBook Pro 14 (M1 Pro)", family: "M1", cpu: "M1 Pro", year: 2021),
        "MacBookPro18,4": Product(name: "MacBook Pro 14 (M1 Max)", family: "M1", cpu: "M1 Max", year: 2021),
        "Mac14,7": Product(name: "MacBook Pro 13 (M2)", family: "M2", cpu: "M2", year: 2022),
        "Mac14,5": Product(name: "MacBook Pro 14 (M2 Max)", family: "M2", cpu: "M2 Max", year: 2023),
        "Mac14,6": Product(name: "MacBook Pro 16 (M2 Max)", family: "M2", cpu: "M2 Max", year: 2023),
        "Mac14,9": Product(name: "MacBook Pro 14 (M2 Pro)", family: "M2", cpu: "M2 Pro", year: 2023),
        "Mac14,10": Product(name: "MacBook Pro 16 (M2 Pro)", family: "M2", cpu: "M2 Pro", year: 2023),
        "Mac15,3": Product(name: "MacBook Pro 14 (M3)", family: "M3", cpu: "M3", year: 2023),
        "Mac15,6": Product(name: "MacBook Pro 14 (M3 Pro)", family: "M3", cpu: "M3 Pro", year: 2023),
        "Mac15,7": Product(name: "MacBook Pro 16 (M3 Pro)", family: "M3", cpu: "M3 Pro", year: 2023),
        "Mac15,8": Product(name: "MacBook Pro 14 (M3 Max)", family: "M3", cpu: "M3 Max", year: 2023),
        "Mac15,9": Product(name: "MacBook Pro 16 (M3 Max)", family: "M3", cpu: "M3 Max", year: 2023),
        "Mac16,1": Product(name: "MacBook Pro 14 (M4 Pro)", family: "M4", cpu: "M4 Pro", year: 2024),
        "Mac16,5": Product(name: "MacBook Pro 16 (M4 Max)", family: "M4", cpu: "M4 Max", year: 2024),
        "Mac16,6": Product(name: "MacBook Pro 16 (M4 Pro)", family: "M4", cpu: "M4 Pro", year: 2024),
        "Mac16,7": Product(name: "MacBook Pro 14 (M4)", family: "M4", cpu: "M4", year: 2024),
        "Mac16,8": Product(name: "MacBook Pro 14 (M4 Max)", family: "M4", cpu: "M4 Max", year: 2024),
        "iMac21,1": Product(name: "iMac 24-Inch (M1)", family: "M1", cpu: "M1", year: 2021),
        "iMac21,2": Product(name: "iMac 24-Inch (M1)", family: "M1", cpu: "M1", year: 2021),
        "Mac15,4": Product(name: "iMac 24-Inch (M3, 8 CPU/8 GPU)", family: "M3", cpu: "M3", year: 2023),
        "Mac15,5": Product(name: "iMac 24-Inch (M3, 8 CPU/10 GPU)", family: "M3", cpu: "M3", year: 2023),
        "Mac16,2": Product(name: "iMac 24-Inch (M4, 8 CPU/8 GPU)", family: "M4", cpu: "M4", year: 2024),
        "Mac16,3": Product(name: "iMac 24-Inch (M4, 10 CPU/10 GPU)", family: "M4", cpu: "M4", year: 2024)
    ]
}
