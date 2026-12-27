import SwiftUI
import TelemetryCore

struct IntervalControl: View {
    @ObservedObject var monitor: Monitor
    let source: Collector
    @State private var open = false

    var seconds:Int { monitor.periods[source] ?? 0 }
    func label(_ n:Int) -> String {
        if n == 0 { return "Off" }
        return n % 60 == 0 ? "\(n/60) min" : "\(n) sec"
    }
    func choose(_ n:Int) { monitor.setPeriod(source,n); open = false }
    var body: some View {
        Button {
            open = true
        } label: {
            HStack { Text(label(seconds)).monospacedDigit(); Spacer(); Image(systemName:"chevron.up.chevron.down").font(.caption2) }
                .frame(width:74)
        }.controlSize(.small).accessibilityLabel(source.title+" interval, "+label(seconds))
        .sheet(isPresented:$open) {
            IntervalDialog(source:source, seconds:seconds, open:$open, choose:choose)
        }
    }
}

private struct IntervalDialog: View {
    let source: Collector
    let seconds: Int
    @Binding var open: Bool
    let choose: (Int) -> Void
    @State private var input = ""
    func label(_ n:Int) -> String {
        if n == 0 { return "Off" }
        return n % 60 == 0 ? "\(n/60) min" : "\(n) sec"
    }
    var body: some View {
            VStack(alignment:.leading,spacing:12) {
                Text(source.title + " refresh").font(.headline)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:6) {
                    ForEach(source.intervals,id:\.self) { n in
                        Button { choose(n) } label: { Text(label(n)).frame(maxWidth:.infinity) }
                            .controlSize(.small).foregroundStyle(n == seconds ? Color.mint : Color.primary)
                    }
                }
                Divider()
                HStack {
                    TextField("1–600",text:$input).frame(width:60)
                    Text("seconds").foregroundStyle(.secondary)
                    Spacer()
                    Button("Apply") { if let n=Int(input) { choose(n) } }
                        .disabled(!(1...600).contains(Int(input) ?? 0)).keyboardShortcut(.defaultAction)
                }
                Button("Cancel") { open = false }.keyboardShortcut(.cancelAction)
                Button("Turn off " + source.title) { choose(0) }.buttonStyle(.link)
            }.padding(16).frame(width:318)
             .onAppear { input = seconds == 0 ? "" : String(seconds) }
    }
}

struct DrivePicker: View {
    @ObservedObject var monitor: Monitor
    @State private var open = false
    var body: some View {
        Button("Choose drives…") { open = true }
            .buttonStyle(.link).font(.caption)
            .sheet(isPresented:$open) { DriveDialog(monitor:monitor,open:$open) }
    }
}

private struct DriveDialog: View {
    @ObservedObject var monitor: Monitor
    @Binding var open: Bool
    @State private var mounted:[Drive] = Drive.mounted()
    private var list:[Drive] {
        mounted + monitor.drives.filter { drive in !mounted.contains(where: { $0.id == drive.id }) }
    }
    var body: some View {
                VStack(alignment:.leading,spacing:12) {
                    HStack {
                        Text("Monitor drives").font(.headline)
                        Spacer()
                        Button { mounted = Drive.mounted() } label: { Image(systemName:"arrow.clockwise") }
                            .help("Rescan mounted volumes")
                    }
                    Text("Choose one or more local volumes. Each reports its own free space.").foregroundStyle(.secondary).font(.callout)
                    ScrollView {
                        VStack(alignment:.leading,spacing:12) {
                            ForEach(list) { drive in
                                Toggle(isOn:Binding(get:{monitor.drives.contains(where:{$0.id == drive.id})},
                                                    set:{monitor.select(drive,$0)})) {
                                    VStack(alignment:.leading,spacing:2) {
                                        Text(drive.name).lineLimit(1)
                                        Text(mounted.contains(drive) ? drive.path : "Disconnected").foregroundStyle(.secondary).font(.caption)
                                    }.frame(maxWidth:.infinity,alignment:.leading)
                                }
                            }
                        }
                    }.frame(height:min(230,CGFloat(max(1,list.count))*48))
                    Divider()
                    Text("New drives stay local until selected under MQTT → Readings.").font(.caption).foregroundStyle(.secondary)
                    HStack { Text("\(monitor.drives.count) selected"); Spacer(); Button("Done") { open = false }.keyboardShortcut(.defaultAction) }
                }.frame(width:310).padding(16)
    }
}
