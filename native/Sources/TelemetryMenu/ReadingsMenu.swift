import SwiftUI
import TelemetryCore

/// Uses the dashboard's samples, including the last snapshot when paused.
struct ReadingsMenu: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var publisher: PublisherModel

    private func row(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 17).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(label).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 10)
            Text(value.isEmpty ? "—" : value).monospacedDigit().fontWeight(.medium)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private func value(_ source: Collector, _ key: String, _ unit: String, digits: Int = 0) -> String {
        guard let n = monitor.readings[source]?.values[key], n.isFinite else { return "" }
        return n.formatted(.number.precision(.fractionLength(digits)).grouping(.never)) + unit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Mac Telemetry").fontWeight(.semibold)
                Spacer()
                Text(monitor.status).font(.caption).foregroundStyle(.secondary)
            }
            if monitor.enabled.contains(.powerlog) {
                Divider()
                row("cpu", "CPU usage", value(.powerlog, "cpu_util", "%"))
                row("speedometer", "CPU frequency", value(.powerlog, "cpu_freq", " MHz"))
            }
            if monitor.enabled.contains(.smc) {
                Divider()
                row("thermometer.medium", "CPU temperature", value(.smc, "cpu_package_temp", " °C", digits: 1))
                row("bolt", "CPU power", value(.smc, "processor_power", " W", digits: 1))
                row("fan", monitor.seenSMC.contains("fan2_speed") ? "Fan 1" : "Fan speed",
                    value(.smc, "fan_speed", " rpm"))
                if monitor.seenSMC.contains("fan2_speed") {
                    row("fan", "Fan 2", value(.smc, "fan2_speed", " rpm"))
                }
                if !monitor.seenSMC.isDisjoint(with: ["battery_pct", "charge_target_pct"]) {
                    Divider()
                    row("battery.75percent", "Battery level", value(.smc, "battery_pct", "%"))
                    row("target", "Charging target", value(.smc, "charge_target_pct", "%"))
                }
            }
            if monitor.enabled.contains(.ssd) {
                Divider()
                ForEach(monitor.drives) { drive in
                    row("externaldrive", drive.name, value(.ssd, drive.key, " GB free", digits: 1))
                }
            }
            if monitor.enabled.isEmpty {
                Text("Enable readings in Settings.").foregroundStyle(.secondary)
            }
            Divider()
            Label(publisher.status, systemImage: publisher.issue == nil ? "antenna.radiowaves.left.and.right" : "exclamationmark.triangle")
                .font(.caption).foregroundStyle(publisher.issue == nil ? Color.secondary : .orange)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 15).padding(.vertical, 9)
        .frame(width: 284)
        .fixedSize(horizontal: false, vertical: true)
    }
}
