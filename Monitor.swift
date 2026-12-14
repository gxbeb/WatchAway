import Foundation

enum Reading: Equatable {
    case signal(Int), missing, off, error
    var value: Int? { if case .signal(let v) = self { return v }; return nil }
}

func decode(_ data: Data, target: String) -> Reading {
    guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String:Any],
          let root = (json["SPBluetoothDataType"] as? [[String:Any]])?.first,
          let controller = root["controller_properties"] as? [String:Any],
          let state = controller["controller_state"] as? String else { return .error }
    guard state == "attrib_on" else { return state == "attrib_off" ? .off : .error }
    for key in ["device_connected","device_not_connected"] {
        for group in root[key] as? [[String:Any]] ?? [] {
            for case let item as [String:Any] in group.values {
                guard item["device_address"] as? String == target else { continue }
                if let raw = item["device_rssi"], let v = Int(String(describing:raw)), (-126 ... -1).contains(v) { return .signal(v) }
            }
        }
    }
    return .missing
}

func address(for name:String, in data:Data) -> String? {
    guard let json = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any],
          let root = (json["SPBluetoothDataType"] as? [[String:Any]])?.first else {return nil}
    var matches = Set<String>()
    for key in ["device_connected","device_not_connected"] {
        for group in root[key] as? [[String:Any]] ?? [] {
            if let item = group[name] as? [String:Any], let value = item["device_address"] as? String, !value.isEmpty { matches.insert(value) }
        }
    }
    return matches.count == 1 ? matches.first : nil
}

func sample(target:String) -> Reading {
    guard let data = bluetoothReport() else {return .error}
    return decode(data,target:target)
}

func bluetoothReport() -> Data? {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath:"/usr/sbin/system_profiler")
    p.arguments = ["-json","SPBluetoothDataType","-timeout","5"]
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return nil }
    DispatchQueue.global().asyncAfter(deadline:.now()+8) { if p.isRunning { p.terminate() } }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return p.terminationStatus == 0 ? data : nil
}

struct Monitor {
    var armed = false
    var nearCount = 0
    var awaySince: Double?
    var remaining: Int?
    var last: Int?
    var changed = 0.0
    var stale = false
    var needsChange = false

    // Require a new observation after a lock, even if macOS holds a cached value.
    mutating func reset() {
        let old = last
        self = Monitor()
        last = old
        needsChange = old != nil
    }
    mutating func update(_ reading: Reading, now:Double, limit:Int, delay:Int, fresh:Bool = false) -> Bool {
        if fresh || last != reading.value {
            changed = now
            needsChange = false
            last = reading.value
        }
        stale = last != nil && now - changed >= 150
        let level = stale ? -130 : (last ?? -130)
        if !armed {
            nearCount = level >= limit + 5 && !needsChange ? nearCount + 1 : 0
            armed = nearCount >= 3
            return false
        }
        if level >= limit {
            awaySince = nil
            remaining = nil
        } else {
            if awaySince == nil { awaySince = now }
            remaining = max(0,delay - Int(now - (awaySince ?? now)))
            if remaining == 0 { reset(); return true }
        }
        return false
    }
}
