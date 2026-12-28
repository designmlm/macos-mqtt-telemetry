import SwiftUI
import TelemetryCore

private let mint = Color(red: 0.39, green: 0.90, blue: 0.77)
private let blue = Color(red: 0.50, green: 0.75, blue: 1)
private let peach = Color(red: 1, green: 0.69, blue: 0.47)
private let panel = Color.white.opacity(0.055)

struct Dashboard: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var publisher: PublisherModel
    let settings: () -> Void
    private func number(_ source: Collector, _ key: String, _ digits: Int = 0) -> String {
        guard let value = monitor.readings[source]?.values[key] else { return "—" }
        return value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))
    }
    private func tile(_ title: String, _ icon: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: icon).foregroundStyle(color).font(.system(size: 12, weight: .medium))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.system(size: 30, weight: .medium, design: .rounded)).monospacedDigit()
                Text(unit).font(.body).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(color.opacity(0.085), in: RoundedRectangle(cornerRadius: 13))
    }
    private func metric(_ title: String, _ source: Collector, _ key: String, _ unit: String, _ digits: Int = 0) -> some View {
        HStack(spacing: 5) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(number(source, key, digits)).monospacedDigit().fontWeight(.medium)
            Text(unit).foregroundStyle(.secondary).font(.caption)
        }
        .font(.system(size: 12))
    }
    private func section<Content: View>(_ source: Collector, _ color: Color, @ViewBuilder content: () -> Content) -> some View {
        let reading = monitor.readings[source]
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: source.symbol).foregroundStyle(color).frame(width: 18)
                Text(source.title).font(.headline)
                if source == .ssd { DrivePicker(monitor:monitor) }
                Spacer()
                if let reading {
                    Text(reading.time.formatted(date:.omitted,time:.standard)).font(.caption).foregroundStyle(.secondary)
                        .help(reading.time.formatted(date: .omitted, time: .standard))
                }
                IntervalControl(monitor:monitor,source:source)
            }
            if monitor.enabled.contains(source) || (source == .ssd && monitor.drives.isEmpty) {
                content()
                if let error = reading?.error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(peach).font(.caption).textSelection(.enabled)
                }
            }
            if source == .powerlog && monitor.enabled.contains(.smc) && monitor.seenSMC.contains("processor_power") {
                metric("CPU power", .smc, "processor_power", "W", 2)
                    .help("Updated with the Temps interval.")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(panel, in: RoundedRectangle(cornerRadius: 13))
    }
    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.path.ecg").font(.system(size: 21, weight: .medium))
                .foregroundStyle(mint).frame(width: 39, height: 39)
                .background(mint.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 3) {
                Text("Mac Telemetry").font(.system(size: 19, weight: .semibold))
                HStack(spacing: 5) {
                    Circle().fill(monitor.busy || monitor.running ? mint : Color.secondary).frame(width: 6, height: 6)
                    Text(monitor.status)
                    Text("·  " + publisher.status).foregroundStyle(publisher.issue == nil ? Color.secondary : peach)
                }.font(.caption)
            }
            Spacer()
            Button(action: monitor.refresh) {
                if monitor.busy && !monitor.running {
                    ProgressView().controlSize(.small).frame(width: 18, height: 18)
                } else {
                    Image(systemName: "arrow.clockwise").frame(width: 18, height: 18)
                }
            }
            .help("Read enabled sensors once (⌘R)").accessibilityLabel("Refresh now")
            .keyboardShortcut("r").disabled(monitor.busy || monitor.enabled.isEmpty)
            Button(action: monitor.toggle) {
                Label(monitor.running ? "Pause" : "Start monitoring", systemImage: monitor.running ? "pause.fill" : "play.fill")
                    .fontWeight(.medium).foregroundStyle(.black).padding(.vertical, 3)
            }
            .buttonStyle(.borderedProminent).tint(mint)
            .disabled(monitor.enabled.isEmpty || (monitor.busy && !monitor.running))
            Button(action: settings) {
                Image(systemName: "gearshape").font(.system(size: 16)).frame(width: 20, height: 20)
            }
            .help("Settings (⌘,)").accessibilityLabel("Settings").keyboardShortcut(",")
        }
    }
    private static let model: String = {
        var buffer = [CChar](repeating:0,count:256)
        var size = buffer.count
        guard sysctlbyname("machdep.cpu.brand_string",&buffer,&size,nil,0) == 0 else { return "CPU model unavailable" }
        return String(cString:buffer).replacingOccurrences(of:"(R)",with:"").replacingOccurrences(of:"(TM)",with:"")
            .replacingOccurrences(of:" CPU @ ",with:" · ").replacingOccurrences(of:"GHz",with:" GHz")
            .split(separator:" ").joined(separator:" ")
    }()
    private static let topology: String = {
        var count: Int32 = 0
        var size = MemoryLayout.size(ofValue: count)
        guard sysctlbyname("hw.physicalcpu", &count, &size, nil, 0) == 0, count > 0 else {
            return "Each logical CPU shows its average while active."
        }
        let cores = count == 1 ? "1 core" : "\(count) cores"
        return "\(cores) · \(CPUFrequency.logicalCount) hardware threads · Each thread averages only its active time."
    }()
    private var cpu: some View {
        section(.powerlog, mint) {
            Text(Self.model).font(.system(size:14,weight:.medium)).foregroundStyle(mint)
                .frame(maxWidth:.infinity,alignment:.leading)
            if monitor.history.count > 1 {
                ChartLine(points: monitor.history).frame(height: 32)
                    .help("CPU usage · last \(monitor.history.count) readings · 0–100%")
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("Active frequency · 1 s average").font(.system(size: 13, weight: .medium))
                Spacer()
                Text(number(.powerlog, "cpu_freq")).font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(mint)
                Text("MHz").font(.caption).foregroundStyle(.secondary)
            }
            .help("Average over one second, weighted by each logical CPU’s active time.")
            Text(Self.topology)
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help("Threads on the same core share a clock. Their averages can differ when they are active at different times.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 106), spacing: 8)], spacing: 8) {
                ForEach(0..<CPUFrequency.logicalCount, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Logical CPU \(i)").font(.caption).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(number(.powerlog, CPUFrequency.key(i)))
                                .font(.system(size: 15, weight: .medium, design: .rounded)).monospacedDigit()
                            Text("MHz").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9).background(mint.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
                    .help("Active-time average for logical CPU \(i). A dash indicates no measurement.")
                }
            }
        }
    }
    private var thermal: some View {
        section(.smc, peach) {
            let keys = Monitor.temperatureKeys(for: monitor.seenSMC)
            if monitor.seenSMC.isEmpty {
                Text("Available sensors appear after a successful reading.").font(.caption).foregroundStyle(.secondary)
            } else if keys.isEmpty {
                Text("No additional temperature sensors detected.").font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
                ForEach(keys,id:\.self) { key in
                    if let info = Publication.metrics[key] {
                        metric(info.0, .smc, key, info.1)
                    }
                }
            }
        }
    }
    var body: some View {
        VStack(spacing: 11) {
            header.padding(.bottom, 6)
            HStack(spacing: 10) {
                tile("CPU usage", "waveform.path.ecg", number(.powerlog, "cpu_util", 1), "%", mint)
                tile("CPU sensor", "thermometer.medium", number(.smc, "cpu_package_temp", 1), "°C", peach)
                if monitor.seenSMC.contains("fan2_speed") {
                    VStack(spacing: 9) {
                        metric("Fan 1", .smc, "fan_speed", "RPM")
                        metric("Fan 2", .smc, "fan2_speed", "RPM")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(12).background(blue.opacity(0.085), in: RoundedRectangle(cornerRadius: 13))
                } else {
                    tile("Fan speed", "fanblades", number(.smc, "fan_speed"), "RPM", blue)
                }
            }
            if let issue = publisher.issue {
                Text(issue).foregroundStyle(peach).font(.caption)
            }
            cpu
            thermal
            section(.ssd, blue) {
                if monitor.drives.isEmpty {
                    Text("Select a drive to monitor its available space.").foregroundStyle(.secondary).font(.callout)
                }
                ForEach(monitor.drives) { drive in
                    HStack {
                        Text(drive.name).lineLimit(1).help(drive.path)
                        Spacer()
                        if let reading = monitor.readings[.ssd], reading.values[drive.key] == nil {
                            Text("Unavailable").font(.caption).foregroundStyle(peach)
                        } else {
                            Text(number(.ssd,drive.key,2)).monospacedDigit().fontWeight(.medium)
                            Text("GB free").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            HStack {
                if monitor.enabled.isEmpty {
                    Text("Select a polling interval to enable a sensor.")
                } else if monitor.readings.isEmpty {
                    Text("Refresh once with ⌘R or start automatic readings.")
                } else {
                    Text(monitor.running ? "Monitoring continues when this window is closed." : "Automatic readings paused.")
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q").buttonStyle(.link)
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 3)
        }
        .padding(20).frame(width: 556)
        .background(Color(red: 0.075, green: 0.088, blue: 0.11))
        .environment(\.colorScheme, .dark)
    }
}

private struct ChartLine: View {
    let points: [Double]
    var body: some View {
        Canvas { context, size in
            var path = Path()
            for (index, value) in points.enumerated() {
                let x = size.width * Double(index) / Double(max(1, points.count - 1))
                let point = CGPoint(x: x, y: size.height * (1 - value / 100))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            context.stroke(path, with: .color(mint), lineWidth: 1.5)
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            path.closeSubpath()
            context.fill(path, with: .color(mint.opacity(0.1)))
        }
    }
}
