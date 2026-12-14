import CoreBluetooth
import Foundation

struct Candidate: Identifiable {
    let id: UUID
    let name: String
    let signal: Int

    // A name is a hint only. Never infer ownership or select a device from it.
    var watchRank: Int {
        let words = name.lowercased().split { !$0.isLetter && !$0.isNumber }
        let compact = words.joined()
        if compact.contains("applewatch") || (name.contains("") && words.contains("watch")) { return 2 }
        if words.contains("watch") || words.contains("iwatch") ||
            words.contains(where: { $0.hasPrefix("watch") && $0.dropFirst(5).first?.isNumber == true }) { return 1 }
        return 0
    }

    static func visible(_ devices: [Candidate], likelyOnly: Bool) -> [Candidate] {
        guard likelyOnly else { return devices }
        return devices.filter { $0.watchRank > 0 }.sorted {
            if $0.watchRank != $1.watchRank { return $0.watchRank > $1.watchRank }
            return $0.signal > $1.signal
        }
    }
}

// Only a user-selected identifier can feed the proximity monitor.
@MainActor final class Radio: NSObject, @preconcurrency CBCentralManagerDelegate {
    var id: UUID? = UserDefaults.standard.string(forKey:"watchID").flatMap(UUID.init(uuidString:))
    var found: (Candidate) -> Void = { _ in }
    var manager: CBCentralManager?
    var receive: (Reading,Bool) -> Void = {_,_ in}
    var stateChanged: () -> Void = {}
    var expiration: Timer?
    var matched = false
    var scanning = false
    var ready: Bool { manager?.state == .poweredOn }
    func start() {
        guard manager == nil, CBManager.authorization != .denied, CBManager.authorization != .restricted else { return }
        manager = CBCentralManager(delegate:self,queue:.main,options:[CBCentralManagerOptionShowPowerAlertKey:false])
    }
    func centralManagerDidUpdateState(_ central:CBCentralManager) {
        stop()
        stateChanged()
    }
    func stop(){
        expiration?.invalidate()
        expiration = nil
        scanning = false
        if manager?.isScanning == true { manager?.stopScan() }
    }
    func scan(){
        guard ready, !scanning else { return }
        scanning = true
        manager?.scanForPeripherals(withServices:nil,options:[CBCentralManagerScanOptionAllowDuplicatesKey:false])
        let t = Timer(timeInterval:id == nil ? 12 : 4,target:self,selector:#selector(expired),userInfo:nil,repeats:false)
        expiration = t
        RunLoop.main.add(t,forMode:.common)
    }
    @objc func expired(){
        guard scanning else { return }
        stop()
        receive(.missing,false)
    }
    func centralManager(_ central:CBCentralManager,didDiscover peripheral:CBPeripheral,advertisementData:[String:Any],rssi RSSI:NSNumber){
        guard scanning, (-126 ... -1).contains(RSSI.intValue) else { return }
        guard let id else {
            guard let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String,
                  !name.isEmpty else {return}
            found(Candidate(id:peripheral.identifier,name:name,signal:RSSI.intValue))
            return
        }
        guard peripheral.identifier == id else {return}
        stop()
        matched = true
        receive(.signal(RSSI.intValue),true)
    }
}
