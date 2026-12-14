import OSLog
import SwiftUI
import CoreBluetooth
import ServiceManagement

typealias LockFunction = @convention(c) () -> Int32
let lockFunction: LockFunction? = {
    guard let h = dlopen("/System/Library/PrivateFrameworks/login.framework/login",RTLD_LAZY),
          let symbol = dlsym(h,"SACLockScreenImmediate") else { return nil }
    return unsafeBitCast(symbol,to:LockFunction.self)
}()

func locked() -> Bool {
    let s = CGSessionCopyCurrentDictionary() as? [String:Any]
    return s?["CGSSessionScreenIsLocked"] as? Bool == true || s?["kCGSessionOnConsoleKey"] as? Bool == false
}

@MainActor final class Model: ObservableObject {
    let defaults = UserDefaults.standard
    var target: String? { defaults.string(forKey:"watchAddress") }
    @Published var watchName = UserDefaults.standard.string(forKey:"watchName") ?? ""
    @Published var candidates = [Candidate]()
    @Published var likelyOnly = true
    var visibleDevices: [Candidate] { Candidate.visible(candidates,likelyOnly:likelyOnly) }
    @Published var scanning = false
    func findWatches() {
        guard radio.id == nil, !paused else {return}
        guard radio.ready else {
            scanning = false
            source = "Enable Bluetooth and allow access"
            return
        }
        candidates = []
        scanning = true
        source = "Scanning nearby devices…"
        radio.scan()
    }
    func choose(_ device:Candidate?) {
        enabled = false
        generation += 1
        busy = false
        radio.stop()
        radio.id = device?.id
        radio.matched = false
        nextScan?.invalidate()
        fallbackAfter = 0
        reading = nil
        history = []
        candidates = []
        scanning = false
        defaults.removeObject(forKey:"watchAddress")
        defaults.set(device?.id.uuidString,forKey:"watchID")
        defaults.set(device?.name,forKey:"watchName")
        watchName = device?.name ?? ""
        guard let device else { findWatches(); return }
        source = "Checking Bluetooth"
        Task {
            let result = await Task.detached(priority:.utility) {
                bluetoothReport().flatMap { address(for:device.name,in:$0) }
            }.value
            if radio.id == device.id { defaults.set(result,forKey:"watchAddress") }
        }
        poll()
    }
    @Published var enabled = UserDefaults.standard.bool(forKey:"enabled") {
        didSet { defaults.set(enabled,forKey:"enabled"); restart() }
    }
    @Published var limit = UserDefaults.standard.integer(forKey:"limit") == 0 ? -73 : UserDefaults.standard.integer(forKey:"limit") {
        didSet { defaults.set(limit,forKey:"limit"); onChange() }
    }
    @Published var delay = UserDefaults.standard.integer(forKey:"delay") == 0 ? 25 : UserDefaults.standard.integer(forKey:"delay") {
        didSet { defaults.set(delay,forKey:"delay"); onChange() }
    }
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var note = ""
    @Published var monitor = Monitor()
    @Published var reading: Reading?
    @Published var history = [Int]()
    var activity: NSObjectProtocol?
    func maintainTiming() {
        if enabled && !paused && activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options:.userInitiatedAllowingIdleSystemSleep,reason:"Monitor watch proximity while auto-lock is enabled")
        } else if !enabled || paused, let token = activity {
            ProcessInfo.processInfo.endActivity(token)
            activity = nil
        }
    }
    var paused = false
    var onChange: () -> Void = {}
    var title: String {
        if radio.id == nil { return "Choose your watch" }
        if lockFunction == nil { return "Lock service unavailable" }
        if paused { return "Mac locked" }
        if let n = monitor.remaining { return (enabled ? "Locking in " : "Would lock in ") + "\(n)s" }
        if reading == nil { return "Checking Bluetooth…" }
        if reading == .off { return "Bluetooth off" }
        if reading == .error { return "Bluetooth read failed" }
        if monitor.stale { return "Waiting for fresh signal" }
        if monitor.armed { return enabled ? "Armed · Watch nearby" : "Preview · Watch nearby" }
        return "Waiting for nearby watch"
    }
    var symbol: String {
        if monitor.remaining != nil { return "timer" }
        if enabled { return monitor.armed ? "lock.shield.fill" : "exclamationmark.shield" }
        return "applewatch"
    }
    func restart() {
        maintainTiming()
        countdown?.invalidate()
        monitor = Monitor()
        note = ""
        onChange()
    }
    let radio = Radio()
    @Published var source = "Checking Bluetooth"
    var nextScan: Timer?
    var countdown: Timer?
    var generation = 0
    private let diagnostics = Logger(subsystem:"com.gxbeb.WatchAway",category:"monitor")
    private var reportedMode = ""
    var busy = false
    var fallbackAfter = 0.0
    var now: Double { ProcessInfo.processInfo.systemUptime }
    var observing: Bool { CommandLine.arguments.contains("--observe") }
    func start(){
        radio.found = { [weak self] device in
            guard let self, !self.candidates.contains(where:{$0.id == device.id}) else {return}
            self.candidates.append(device)
        }
        radio.receive = { [weak self] reading,fresh in
            guard let self, !self.paused else { return }
            if self.radio.id == nil {
                self.scanning = false
                self.source = "Scan complete"
                return
            }
            if !fresh && !self.radio.matched && self.target != nil {
                self.fallbackAfter = self.now + 20
                self.fallback()
            } else {
                self.source = "Live Bluetooth"
                self.accept(reading,fresh:fresh)
            }
        }
        radio.stateChanged = { [weak self] in
            guard let self else {return}
            self.generation += 1
            self.busy = false
            self.fallbackAfter = 0
            self.poll()
        }
        radio.start()
        if radio.manager == nil { poll() } else { schedule(2) }
    }
    func suspend(){
        paused = true
        maintainTiming()
        generation += 1
        busy = false
        radio.stop()
        scanning = false
        nextScan?.invalidate()
        countdown?.invalidate()
        monitor.reset()
        reading = nil
        onChange()
    }
    func resume(){
        guard paused else {return}
        paused = false
        maintainTiming()
        poll()
    }
    func schedule(_ seconds:Double) {
        nextScan?.invalidate()
        let t = Timer(timeInterval:seconds,target:self,selector:#selector(poll),userInfo:nil,repeats:false)
        t.tolerance = seconds > 2 ? 0.15 : 0.02
        nextScan = t
        RunLoop.main.add(t,forMode:.common)
    }
    @objc func poll() {
        nextScan?.invalidate()
        guard !paused else {return}
        if locked() { suspend(); return }
        guard !busy, !radio.scanning else {return}
        if radio.id == nil { findWatches(); return }
        if radio.ready && now >= fallbackAfter {
            radio.scan()
        } else if radio.manager?.state == .poweredOff {
            source = "Bluetooth off"
            accept(.off,fresh:false)
        } else {
            fallback()
        }
    }
    func fallback() {
        guard !busy else {return}
        guard let address = target else {
            source = "Check Bluetooth permission"
            accept(.error,fresh:false)
            return
        }
        source = "System Bluetooth fallback"
        busy = true
        let token = generation
        Task {
            let result = await Task.detached(priority:.utility) { sample(target:address) }.value
            guard token == generation else { return }
            busy = false
            accept(result,fresh:false)
        }
    }
    func accept(_ result:Reading,fresh:Bool) {
        guard !paused else {return}
        if locked() { suspend(); return }
        reading = result
        history = Array((history + [result.value ?? -100]).suffix(36))
        evaluate(result,fresh:fresh)
        let mode = source + (monitor.armed ? " armed" : " waiting")
        if mode != reportedMode {
            diagnostics.notice("WatchAway mode: \(mode,privacy:.public)")
            reportedMode = mode
        }
        if observing { print(source,result,title); fflush(stdout) }
        let fast = monitor.remaining != nil || (!monitor.armed && monitor.nearCount > 0)
        let interval:Double = fast ? 0.65 : (monitor.armed ? 2.5 : 5)
        schedule(source == "System Bluetooth fallback" ? (fast ? 1.0 : 4.0) : interval)
    }
    @objc func advance() {
        guard !paused, monitor.awaySince != nil, let reading else { return }
        if locked() { suspend(); return }
        evaluate(reading,fresh:false)
    }
    func evaluate(_ result:Reading,fresh:Bool) {
        let instant = now
        let previous = monitor.awaySince
        let trigger = monitor.update(result,now:instant,limit:limit,delay:delay,fresh:fresh)
        countdown?.invalidate()
        if let start = monitor.awaySince, let n = monitor.remaining {
            let due = start + Double(delay-n+1)
            let t = Timer(timeInterval:max(0.01,due-now+0.002),target:self,selector:#selector(advance),userInfo:nil,repeats:false)
            countdown = t
            RunLoop.main.add(t,forMode:.common)
        } else if !trigger, let start = previous {
            note = "Signal recovered after \(Int(instant-start))s · timer canceled"
        }
        if trigger {
            let time = Date().formatted(date:.omitted,time:.standard)
            if enabled && !observing {
                requestLock(time:time)
            } else { note = "Would have locked at " + time }
        }
        onChange()
    }
    @Published var permission: OSStatus?
    var permissionPending = false
    var lockCount = 0
    func authorize(ask:Bool) {
        guard !observing, !permissionPending else {return}
        permissionPending = true
        Task {
            let status = await Task.detached(priority:.userInitiated) {
                SessionLock.permission(ask:ask)
            }.value
            permissionPending = false
            permission = status
            diagnostics.notice("Lock event permission: \(status,privacy:.public)")
        }
    }
    func requestLock(time:String) {
        let prior = lockCount
        if permission == noErr {
            do {
                try SessionLock.send()
                diagnostics.notice("Sent normal lock event")
                note = "Lock requested at " + time
                DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { [weak self] in
                    guard let self else {return}
                    if self.lockCount != prior || locked() {
                        self.note = "Locked at " + time
                    } else if self.enabled {
                        self.fallbackLock(time:time)
                    } else { self.note = "Lock unconfirmed at " + time }
                }
                return
            } catch {
                let status = (error as NSError).code
                diagnostics.error("Lock event failed: \(status,privacy:.public)")
                permission = OSStatus(status)
            }
        }
        fallbackLock(time:time)
    }
    func fallbackLock(time:String) {
        diagnostics.notice("Using short-timeout fallback")
        if let f = lockFunction, f() == 0 {
            note = "Fallback lock requested at " + time
        } else { note = "Lock request failed at " + time; NSSound.beep() }
    }
    func setLogin(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { note = error.localizedDescription }
        login = SMAppService.mainApp.status == .enabled
    }
}

struct Panel: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Image(systemName:"applewatch").font(.title)
                VStack(alignment:.leading) {
                    Text("WatchAway").font(.headline)
                    Text(m.watchName.isEmpty ? "Set up your watch" : m.watchName).lineLimit(1).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Auto-lock",isOn:$m.enabled).toggleStyle(.switch).disabled(lockFunction == nil || m.radio.id == nil)
            }
            if m.radio.id == nil {
                Picker("Show devices",selection:$m.likelyOnly) {
                    Text("Likely watches").tag(true)
                    Text("All devices").tag(false)
                }.pickerStyle(.segmented).labelsHidden()
                Text(m.likelyOnly ? "Apple Watch names appear first, then other watch names. Stronger signals rank higher within each group." : "Choose your watch by name. Bring it closer and rescan to check its signal.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                HStack {
                    Text(m.source).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Rescan") { m.findWatches() }.disabled(m.scanning)
                }
                let devices = m.visibleDevices
                if devices.isEmpty {
                    VStack(spacing:9) {
                        if m.scanning {
                            ProgressView().controlSize(.small)
                            Text(m.likelyOnly ? "Looking for watches…" : "Looking for devices…")
                        } else {
                            Image(systemName:"applewatch").font(.title2)
                            Text(m.likelyOnly ? "No watch names found" : "No named devices found").fontWeight(.medium)
                        }
                        if m.likelyOnly {
                            Button("Show all devices (\(m.candidates.count))") { m.likelyOnly = false }.buttonStyle(.link)
                        }
                    }.frame(maxWidth:.infinity).frame(height:170)
                } else {
                    ScrollView {
                        LazyVStack(spacing:6) {
                            ForEach(devices) { candidate in
                                Button { m.choose(candidate) } label: {
                                    HStack(spacing:9) {
                                        Image(systemName:candidate.watchRank > 0 ? "applewatch" : "dot.radiowaves.left.and.right")
                                            .frame(width:20)
                                        VStack(alignment:.leading,spacing:2) {
                                            Text(candidate.name).lineLimit(1).truncationMode(.middle)
                                            Text("ID · " + String(candidate.id.uuidString.suffix(4))).font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength:2)
                                        Text("\(candidate.signal) dBm").font(.callout).monospacedDigit()
                                    }.padding(.vertical,5).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                                }.help(candidate.name)
                            }
                        }
                    }.frame(height:170)
                }
            } else {
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Circle().fill(m.monitor.remaining != nil ? Color.orange : m.monitor.armed ? .mint : .secondary).frame(width:8,height:8)
                    Text(m.title).fontWeight(.medium)
                    Spacer()
                    Text(m.reading?.value.map { "\($0) dBm" } ?? "—").monospacedDigit()
                }
                Canvas { c,s in
                    let step = s.width/36
                    func y(_ v:Int) -> CGFloat { CGFloat(max(0,min(1,Double(-v-30)/70))) * s.height }
                    for (i,v) in m.history.enumerated() {
                        let x = CGFloat(36-m.history.count+i)*step
                        let h = max(2,s.height-y(v))
                        c.fill(Path(roundedRect:CGRect(x:x,y:s.height-h,width:step-2,height:h),cornerRadius:2),with:.color(v < m.limit ? .orange : .mint))
                    }
                    var p = Path()
                    p.move(to:CGPoint(x:0,y:y(m.limit)))
                    p.addLine(to:CGPoint(x:s.width,y:y(m.limit)))
                    c.stroke(p,with:.color(.secondary),style:StrokeStyle(lineWidth:1,dash:[3,3]))
                }.frame(height:52)
                Text(m.source + " · Dashed line marks cutoff").font(.caption).foregroundStyle(.secondary)
            }.padding(12).background(.quaternary,in:RoundedRectangle(cornerRadius:13))
            HStack {
                Text("Signal cutoff")
                Spacer()
                Text("\(m.limit) dBm").monospacedDigit()
                Stepper("",value:$m.limit,in:-90 ... -45).labelsHidden()
            }
            Picker("Lock delay",selection:$m.delay) {
                ForEach([5,10,15,25,30,45,60,90],id:\.self){ Text("\($0)s").tag($0) }
            }
            Text("Arms after 3 readings at \(m.limit+5) dBm or stronger. Timer starts below \(m.limit) dBm or on signal loss. Bluetooth updates can lag.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Text(m.permission == noErr ? "Lock · Normal timeout" : "Lock · Short timeout fallback").font(.callout)
                Spacer()
                if m.permission != noErr {
                    Button("Authorize") { m.authorize(ask:true) }
                }
            }
            if !m.enabled { Text("Preview only. Turn on Auto-lock to lock your Mac.").font(.callout).fontWeight(.medium) }
            if !m.note.isEmpty { Text(m.note).font(.callout).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true) }
            Button("Change watch") { m.choose(nil) }.disabled(m.enabled)
            }
            Divider()
            HStack {
                Toggle("Open at login",isOn:Binding(get:{m.login},set:m.setLogin))
                Spacer()
                Button("Quit WatchAway"){ NSApp.terminate(nil) }
            }
        }.padding(18).frame(width:350).onAppear { m.login = SMAppService.mainApp.status == .enabled }
    }
}

final class WatchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
    override func resignKey() { super.resignKey(); orderOut(nil) }
}

#if !TIMING_TEST
@main
#endif
@MainActor final class App: NSObject, NSApplicationDelegate {
    let model = Model()
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    let panel = WatchPanel(contentRect:NSRect(x:0,y:0,width:350,height:450),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    lazy var host = NSHostingView(rootView:AnyView(Panel(m:model).background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))))
    static func main() {
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.contentView = host
        NotificationCenter.default.addObserver(self,selector:#selector(place),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        item.button?.target = self
        item.button?.action = #selector(toggle)
        model.onChange = { [weak self] in self?.refresh() }
        refresh()
        if CommandLine.arguments.contains("--check-panel") {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                self.item.button?.performClick(nil)
                DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                    let s = self.panel.screen!
                    let f = self.panel.frame
                    print("Visible",self.panel.isVisible,"frame",f,"content",self.host.fittingSize,"top gap",s.frame.maxY-f.maxY)
                    fflush(stdout)
                    precondition(self.panel.isVisible && s.visibleFrame.contains(f) && f.maxY <= s.frame.maxY-s.safeAreaInsets.top-8 && f.height >= self.host.fittingSize.height)
                    self.model.note = "Would have locked at 12:34:56 AM"
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.4) {
                    let expanded = self.panel.frame
                    print("Expanded",expanded,"size",self.host.fittingSize)
                    fflush(stdout)
                    precondition(s.visibleFrame.contains(expanded) && expanded.maxY <= s.frame.maxY-s.safeAreaInsets.top-8 && expanded.height >= self.host.fittingSize.height)
                    self.item.button?.performClick(nil)
                    precondition(!self.panel.isVisible)
                    NSApp.terminate(nil)
                    }
                }
            }
            return
        }
        let center = DistributedNotificationCenter.default()
        center.addObserver(self,selector:#selector(pauseWatch),name:Notification.Name("com.apple.screenIsLocked"),object:nil)
        center.addObserver(self,selector:#selector(resumeWatch),name:Notification.Name("com.apple.screenIsUnlocked"),object:nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self,selector:#selector(pauseWatch),name:NSWorkspace.willSleepNotification,object:nil)
        workspace.addObserver(self,selector:#selector(resumeWatch),name:NSWorkspace.didWakeNotification,object:nil)
        workspace.addObserver(self,selector:#selector(pauseWatch),name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
        workspace.addObserver(self,selector:#selector(resumeWatch),name:NSWorkspace.sessionDidBecomeActiveNotification,object:nil)
        model.maintainTiming()
        model.start()
        model.authorize(ask:false)
        if model.radio.id == nil && !model.observing { toggle() }
    }
    @objc func pauseWatch(_ note:Notification) {
        if note.name.rawValue == "com.apple.screenIsLocked" { model.lockCount += 1 }
        model.suspend()
    }
    @objc func resumeWatch(_ note:Notification) { model.resume() }
    var previousIcon = ""
    func refresh(){
        if panel.isVisible { DispatchQueue.main.async { if self.panel.isVisible { self.place() } } }
        var icon = model.symbol
        if let n = model.monitor.remaining, n <= 50 { icon = "\(n).circle" }
        let key = icon + model.title
        guard key != previousIcon else { return }
        previousIcon = key
        item.button?.image = NSImage(systemSymbolName:icon,accessibilityDescription:"WatchAway")
        item.button?.toolTip = "WatchAway · " + model.title
    }
    @objc func place(){
        guard let b = item.button, let w = b.window, let s = w.screen ?? NSScreen.main else { return }
        let anchor = w.convertToScreen(b.convert(b.bounds,to:nil))
        let safe = s.visibleFrame.insetBy(dx:8,dy:8)
        let top = min(safe.maxY,s.frame.maxY-s.safeAreaInsets.top-8,anchor.minY-8)
        let width:CGFloat = 350
        let height = max(420,ceil(host.fittingSize.height))
        let x = min(max(safe.minX,round(anchor.midX-width/2)),safe.maxX-width)
        let rect = NSRect(x:x,y:max(safe.minY,top-height),width:width,height:height)
        if panel.frame != rect { panel.setFrame(rect,display:true) }
    }
    @objc func toggle(){
        if panel.isVisible { panel.orderOut(nil); return }
        model.authorize(ask:false)
        place()
        panel.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        if !panel.isVisible { toggle() }
        return true
    }
}
