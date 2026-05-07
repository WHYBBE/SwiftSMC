import SwiftUI
import SwiftSMCCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }
}

@main
struct SwiftSMCApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

@MainActor
final class SensorViewModel: ObservableObject {
    @Published var selectedCategory: SensorCategory = .temperature
    @Published var readings: [SensorCategory: [SensorReading]] = [:]
    @Published var isLoading = false
    @Published var lastUpdated: Date?

    private let service = SensorService()

    func refresh() {
        isLoading = true
        Task.detached(priority: .userInitiated) { [service] in
            let data = service.allReadings(includeHardware: true)
            await MainActor.run {
                self.readings = data
                self.lastUpdated = Date()
                self.isLoading = false
            }
        }
    }
}

struct ContentView: View {
    @StateObject private var model = SensorViewModel()
    @State private var searchText = ""

    var body: some View {
        NavigationSplitView {
            List(selection: $model.selectedCategory) {
                Section("Sensors") {
                    ForEach(SensorCategory.allCases.filter { $0 != .hardware }) { category in
                        sidebarRow(category)
                    }
                }

                Section("System") {
                    sidebarRow(.hardware)
                }
            }
            .navigationTitle("SwiftSMC")
            .toolbar {
                Button(action: model.refresh) {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(model.isLoading)
            }
        } detail: {
            VStack(spacing: 0) {
                header

                Divider()

                if filteredReadings.isEmpty {
                    emptyState
                } else {
                    readingsTable
                }
            }
            .navigationTitle(model.selectedCategory.rawValue)
            .toolbar {
                ToolbarItemGroup {
                    if model.isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button(action: model.refresh) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .keyboardShortcut("r")
                    .disabled(model.isLoading)
                }
            }
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: "Search description, key, value, or source")
        .frame(minWidth: 980, minHeight: 620)
        .task { model.refresh() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Label(model.selectedCategory.rawValue, systemImage: icon(for: model.selectedCategory))
                        .font(.largeTitle.bold())
                    Text(statusText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack(spacing: 10) {
                    metricCard("Visible", value: "\(filteredReadings.count)", systemImage: "line.3.horizontal.decrease.circle")
                    metricCard("Total", value: "\(currentReadings.count)", systemImage: "number.circle")
                    metricCard("Sources", value: "\(sourceCount)", systemImage: "point.3.connected.trianglepath.dotted")
                }
            }

            if !searchText.isEmpty {
                Text("Filtering by \"\(searchText)\"")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .background(.regularMaterial)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: searchText.isEmpty ? "sensor.tag.radiowaves.forward" : "magnifyingglass")
                .font(.system(size: 46, weight: .light))
                .foregroundStyle(.secondary)
            Text(searchText.isEmpty ? "No Readings" : "No Matches")
                .font(.title2.bold())
            Text(searchText.isEmpty ? "No values were returned for this category on this Mac." : "Try a different description, key, value, or source.")
                .foregroundStyle(.secondary)
            Button("Refresh", action: model.refresh)
                .disabled(model.isLoading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var readingsTable: some View {
        let table = Table(filteredReadings) {
            TableColumn("Description", value: \.description)
            TableColumn("Key", value: \.key)
                .width(min: 72, ideal: 92, max: 120)
            TableColumn("Value", value: \.value)
                .width(min: 120, ideal: 160)
            TableColumn("Source", value: \.type)
                .width(min: 72, ideal: 88, max: 110)
        }

        if #available(macOS 14.0, *) {
            table.alternatingRowBackgrounds(.enabled)
        } else {
            table
        }
    }

    private var currentReadings: [SensorReading] {
        model.readings[model.selectedCategory] ?? []
    }

    private var filteredReadings: [SensorReading] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return currentReadings }
        return currentReadings.filter { reading in
            reading.description.localizedCaseInsensitiveContains(query) ||
                reading.key.localizedCaseInsensitiveContains(query) ||
                reading.value.localizedCaseInsensitiveContains(query) ||
                reading.type.localizedCaseInsensitiveContains(query)
        }
    }

    private var sourceCount: Int {
        Set(currentReadings.map(\.type)).count
    }

    private func sidebarRow(_ category: SensorCategory) -> some View {
        Label {
            Text(category.rawValue)
        } icon: {
            Image(systemName: icon(for: category))
                .symbolRenderingMode(.hierarchical)
        }
        .badge(model.readings[category]?.count ?? 0)
        .tag(category)
    }

    private func metricCard(_ title: String, value: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title3.monospacedDigit().weight(.semibold))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .frame(minWidth: 92, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(.separator.opacity(0.7), lineWidth: 1)
        }
    }

    private var statusText: String {
        if let lastUpdated = model.lastUpdated {
            return "Updated \(lastUpdated.formatted(date: .abbreviated, time: .standard))"
        }
        return model.isLoading ? "Loading sensor data..." : "No data loaded"
    }

    private func icon(for category: SensorCategory) -> String {
        switch category {
        case .battery: return "battery.100"
        case .current: return "bolt.horizontal"
        case .fans: return "fan"
        case .hardware: return "desktopcomputer"
        case .power: return "powerplug"
        case .temperature: return "thermometer.medium"
        case .voltage: return "waveform.path.ecg"
        }
    }
}
