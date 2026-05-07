import Foundation
import SwiftSMCCore

struct CLI {
    let service = SensorService()

    func run(arguments: [String]) -> Int32 {
        var args = Array(arguments.dropFirst())
        var output: OutputFormat = .table
        var command = "all"

        while !args.isEmpty {
            let arg = args.removeFirst()
            switch arg {
            case "-o", "--output":
                guard let value = args.first, let format = OutputFormat(rawValue: value) else {
                    fputs("invalid or missing output format\n", stderr)
                    return 2
                }
                args.removeFirst()
                output = format
            case "-h", "--help", "help":
                printHelp()
                return 0
            case "-v", "--version", "version":
                print("SwiftSMC 1.0")
                return 0
            default:
                command = arg
            }
        }

        switch category(for: command) {
        case .some(let category):
            if command == "all" || command == "everything" || command == "*" {
                print(OutputRenderer.render(service.allReadings(), format: output))
            } else {
                print(OutputRenderer.render(category, readings: service.readings(for: category), format: output))
            }
            return 0
        case .none:
            if command == "raw" {
                service.rawLines().forEach { print($0) }
                return 0
            }
            if command == "guess" {
                fputs("guess is not implemented in the Swift version yet; use the original Go iSMC guess command for thermal correlation mapping.\n", stderr)
                return 2
            }
            fputs("unknown command: \(command)\n", stderr)
            printHelp()
            return 2
        }
    }

    private func category(for command: String) -> SensorCategory? {
        switch command {
        case "all", "everything", "*": return .battery
        case "batt", "battery", "bat": return .battery
        case "curr", "current", "cur": return .current
        case "fans", "fan": return .fans
        case "hw", "hardware", "info": return .hardware
        case "power", "pwr": return .power
        case "temp", "temperature", "tmp": return .temperature
        case "volt", "voltage", "volts": return .voltage
        default: return nil
        }
    }

    private func printHelp() {
        print("""
        Apple SMC information tool implemented in Swift.

        Usage:
          swift-smc [command] [-o table|ascii|json|influx]

        Commands:
          all, everything, *        Display all known sensors, fans and battery status
          batt, battery, bat        Display battery status
          curr, current, cur        Display current sensors
          fans, fan                 Display fans status
          hw, hardware, info        Display hardware information
          power, pwr                Display power sensors
          temp, temperature, tmp    Display temperature sensors
          volt, voltage, volts      Display voltage sensors
          raw                       Display all raw SMC keys
          version                   Display version
        """)
    }
}

exit(CLI().run(arguments: CommandLine.arguments))
