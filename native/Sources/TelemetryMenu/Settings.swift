import ServiceManagement
import SwiftUI
import TelemetryCore

struct TelemetryRoot: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var publisher: PublisherModel
    @State private var editing = false
    var body: some View {
        if editing {
            SettingsScreen(monitor:monitor, publisher: publisher) { editing = false }
        } else {
            Dashboard(monitor:monitor, publisher:publisher) { editing = true }
        }
    }
}

struct SettingsScreen: View {
    @ObservedObject var monitor: Monitor
    private enum Page { case general, connection, readings, guide }
    @State private var page = Page.general
    @ObservedObject var publisher: PublisherModel
    let close: () -> Void
    @State private var draft = Broker()
    @State private var password = ""
    @State private var publishing = false
    @State private var testing = false
    @State private var feedback = ""
    @State private var failed = false
    @State private var testSession: MQTTSession?
    @State private var account = ""
    @State private var loaded = false
    private let accent = Color(red:0.39,green:0.90,blue:0.77)

    private func restore() {
        draft = publisher.config
        if draft.selection == nil { draft.selection = Set(allKeys) }
        account = draft.account
        publishing = publisher.enabled
        do { password = try publisher.savedPassword() }
        catch { failed = true; feedback = error.localizedDescription }
        loaded = true
    }
    private func check() {
        let session = MQTTSession()
        testSession = session
        testing = true
        feedback = ""
        Task {
            do {
                try await session.run(draft,password:password,messages:[])
                feedback = "Connection accepted. No messages sent."
                failed = false
            } catch { failed = true; feedback = error.localizedDescription }
            testing = false
            testSession = nil
        }
    }
    private func save() {
        do {
            try publisher.save(draft,password:password,enabled:publishing)
            close()
        } catch { failed = true; feedback = error.localizedDescription }
    }
    private func field<Content: View>(_ label:String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).frame(width:100,alignment:.leading)
            content()
        }
    }
    private var connection: some View {
        VStack(spacing:10) {
            field("Broker") {
                TextField("Host or IP address",text:$draft.host)
                TextField("Port",text:$draft.port).frame(width:70)
            }
            if publisher.publishOnLaunch && draft.account != publisher.config.account {
                Text("Saving a different broker account turns off automatic MQTT publishing.")
                    .font(.caption).foregroundStyle(.orange)
            }
            field("Transport") {
                Toggle("Use TLS",isOn:$draft.tls).toggleStyle(.switch).controlSize(.small)
                    .onChange(of:draft.tls) { _, value in
                        if value && draft.port == "1883" { draft.port = "8883" }
                        if !value && draft.port == "8883" { draft.port = "1883" }
                    }
                Spacer()
                Text(draft.tls ? "System trust" : "Unencrypted").font(.caption).foregroundStyle(.secondary)
            }
            field("Username") { TextField("Optional",text:$draft.username) }
            field("Password") { SecureField("Stored in macOS Keychain",text:$password) }
        }.textFieldStyle(.roundedBorder)
    }
    private var publication: some View {
        VStack(alignment:.leading,spacing:9) {
            field("Topic prefix") { TextField("mac/monitor/swift",text:$draft.prefix).textFieldStyle(.roundedBorder) }
            Text("Choose values and view their topics in Readings.")
                .foregroundStyle(.secondary).font(.caption)
            if draft.prefix == "mac/monitor" || draft.prefix.hasPrefix("macos-telemetry/") {
                Text("This prefix may overlap a Python publisher. Use a separate prefix for each Mac and app.").foregroundStyle(.orange).font(.caption)
            }
            Toggle("Home Assistant discovery",isOn:$draft.discovery)
            if draft.discovery {
                Text("Only selected readings are advertised. Previously retained configs remain after switching off.").font(.caption).foregroundStyle(.orange)
            }
            Divider()
            Toggle("Publish readings this session",isOn:$publishing).toggleStyle(.switch).controlSize(.small)
            Text("After saving, automatic and manual readings publish at QoS 1. Set launch behavior in General.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private var allKeys: [String] {
        Publication.cpuKeys + monitor.thermalKeys + monitor.drives.map(\.key)
    }
    private func selection(_ key:String) -> Binding<Bool> {
        Binding(get:{draft.allows(key)},set:{ on in
            var keys = draft.selection ?? Set(allKeys)
            if on { keys.insert(key) } else { keys.remove(key) }
            draft.selection = keys
        })
    }
    private func group(_ title:String, keys:[String], suffix:String) -> some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(draft.prefix + "/" + suffix).font(.system(size:10,design:.monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
            }
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],alignment:.leading,spacing:8) {
                ForEach(keys,id:\.self) { key in
                    Toggle(Publication.metrics[key]?.0 ?? key,isOn:selection(key))
                        .help(Publication.sensorHint(key) + " · JSON key " + key)
                }
            }
        }.padding(12).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
    }
    private var readings: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("\(allKeys.filter { draft.allows($0) }.count) of \(allKeys.count) selected").foregroundStyle(accent)
                Spacer()
                Button("All") { draft.selection = Set(allKeys) }
                Button("None") { draft.selection = [] }
            }
            Text("Only checked values are sent or advertised. Local monitoring is independent. A group set to Off sends nothing.")
                .font(.callout).foregroundStyle(.secondary)
            group("CPU activity",keys:Publication.cpuKeys,suffix:"powerlog")
            if monitor.seenSMC.isEmpty {
                Text("Possible sensors shown. Refresh the dashboard to detect available sensors.").font(.caption)
            }
            group("Thermals, fan & battery",keys:monitor.thermalKeys,suffix:"smc_data")
            VStack(alignment:.leading,spacing:9) {
                Text("Drive space").font(.headline)
                if monitor.drives.isEmpty { Text("Choose drives in General first.").foregroundStyle(.secondary) }
                ForEach(monitor.drives) { drive in
                    HStack {
                        Toggle(drive.name+" free",isOn:selection(drive.key))
                        Spacer()
                        Text(draft.prefix + "/" + Publication.suffix(for:drive))
                            .font(.system(size:10,design:.monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }.padding(12).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
            Text("Unchecking a value stops future updates. Previously discovered entities can remain unavailable in Home Assistant.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func step(_ n:String,_ title:String,_ detail:String) -> some View {
        HStack(alignment:.top,spacing:12) {
            Text(n).font(.headline).foregroundStyle(accent).frame(width:24,height:24)
                .background(accent.opacity(0.12),in:Circle())
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    private var guide: some View {
        VStack(alignment:.leading,spacing:17) {
            Text("Create Home Assistant entities").font(.title3.bold())
            step("1","Connect Home Assistant","Under Settings → Devices & services, add or open MQTT. Connect it to your broker. Enable discovery with the default homeassistant prefix.")
            step("2","Connect this Mac","On MQTT connection, use the same broker with an account allowed to publish. Use the broker’s LAN address when it runs on another machine. Test connection checks login only.")
            step("3","Choose the readings","Select the volumes in General and the values in Readings. Keep their collection intervals enabled.")
            step("4","Publish once","On MQTT connection, enable Home Assistant discovery and Publish readings this session. Click Save & enable, then Refresh on the dashboard.")
            step("5","Find your entities","In Settings → Devices & services → MQTT, open Mac Telemetry (Swift). Add its entities to a dashboard. Start monitoring for ongoing updates.")
            Divider()
            Text("No YAML is needed. If nothing appears, check broker permissions for both the state prefix and homeassistant/sensor.").font(.callout).foregroundStyle(.secondary)
            Link("Home Assistant MQTT documentation",destination:URL(string:"https://www.home-assistant.io/integrations/mqtt/#mqtt-discovery")!)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Button(action:close) { Image(systemName:"chevron.left") }.help("Back to dashboard and discard unsaved MQTT changes")
                Text("Settings").font(.title2.bold())
                Spacer()
                Text(publisher.status).font(.caption).foregroundStyle(accent)
            }
            Picker("Settings",selection:$page) {
                Text("General").tag(Page.general)
                Text("MQTT connection").tag(Page.connection)
                Text("Readings").tag(Page.readings)
                Text("Entity setup").tag(Page.guide)
            }.labelsHidden().pickerStyle(.segmented).disabled(testing)
            if page == .general { GeneralSettings(publisher: publisher, monitor: monitor) }
            else if page == .readings { readings }
            else if page == .guide { guide }
            else {
            Group {
                connection.padding(14).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:13))
                publication.padding(14).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:13))
            }.disabled(testing)
            if !draft.tls && !password.isEmpty {
                Text("Without TLS, credentials and readings travel in clear text.").foregroundStyle(.orange).font(.caption)
            }
            if !feedback.isEmpty {
                Text(feedback).font(.callout).foregroundStyle(failed ? Color.orange : accent).textSelection(.enabled)
            } else if let issue = publisher.issue {
                Text(issue).font(.callout).foregroundStyle(.orange)
            } else if let sent = publisher.lastSent {
                Text("Last broker acknowledgement at " + sent.formatted(date:.omitted,time:.standard)).font(.caption)
            } else {
                Text("Test checks authentication without publishing.").font(.caption).foregroundStyle(.secondary)
            }
            }
            HStack {
                if page == .connection { Button(testing ? "Testing…" : "Test connection",action:check).disabled(testing) }
                Spacer()
                if page == .general && loaded { Text("MQTT settings").font(.caption).foregroundStyle(.secondary) }
                if !loaded {
                    Button("Done", action: close).keyboardShortcut(.cancelAction)
                } else {
                    Button("Discard MQTT changes",action:close).keyboardShortcut(.cancelAction)
                    Button(publishing ? "Save & enable" : "Save",action:save)
                        .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black).disabled(testing)
                }
            }
        }.frame(width:516).padding(20).environment(\.colorScheme,.dark)
        .onChange(of: page) { _, value in
            if value != .general && !loaded { restore() }
        }
        .onDisappear { testSession?.cancel() }
        .onChange(of:draft) { _, value in
            if account != value.account {
                account = value.account
                password = ""
                publishing = false
            }
            if loaded && value != publisher.config { feedback = "" }
        }
        .onChange(of:password) { _,_ in if !testing { feedback = "" } }
    }
}

private struct GeneralSettings: View {
    @ObservedObject var publisher: PublisherModel
    @ObservedObject var monitor: Monitor
    @State private var status = SMAppService.mainApp.status
    @State private var failure: String?

    private func setStartup(_ enabled: Bool) {
        failure = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            failure = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Open on startup", isOn: Binding(
                get: { status == .enabled || status == .requiresApproval },
                set: setStartup
            )).toggleStyle(.switch).controlSize(.small)
            Text("Open Mac Telemetry when you log in to this Mac.")
                .font(.caption).foregroundStyle(.secondary)
            if let failure { Text(failure).foregroundStyle(.orange) }
            if status == .requiresApproval {
                Button("Allow Mac Telemetry in Login Items…") {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
            Divider()
            Text("When the app opens").font(.headline)
            Toggle("Start in the menu bar with the window closed", isOn: $monitor.startHidden)
            Toggle("Start monitoring automatically", isOn: $monitor.monitorOnLaunch)
            Toggle("Enable MQTT publishing automatically", isOn: $publisher.publishOnLaunch)
                .disabled(!publisher.hasSavedBroker)
            if !publisher.hasSavedBroker {
                Text("Save your broker settings before enabling automatic publishing.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Applies at login and manual launch. MQTT sends selected readings to " + publisher.config.host + " on automatic and manual refreshes.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            Picker("Menu bar", selection: $monitor.menuMetric) {
                ForEach(MenuMetric.allCases, id: \.self) { metric in
                    Text(metric.title).tag(metric)
                }
            }.frame(maxWidth: 310)
            Text("Live values appear while monitoring. Click the icon for readings, then choose Open Mac Telemetry for the dashboard.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Text("Refresh intervals").font(.headline)
            ForEach(Collector.allCases, id: \.self) { source in
                HStack {
                    Label(source.title, systemImage: source.symbol)
                    if source == .ssd { DrivePicker(monitor: monitor) }
                    Spacer()
                    IntervalControl(monitor: monitor, source: source)
                }
            }
            Text("Temps also controls fan speed and CPU power. General changes apply immediately.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 13))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
            failure = nil
        }
    }
}
