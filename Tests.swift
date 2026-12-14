import Foundation
@main struct Tests {
 static func main(){
    var m = Monitor()
    func tick(_ t:Double,_ r:Reading)->Bool { m.update(r,now:t,limit:-73,delay:25) }
    let near = Reading.signal(-54), far = Reading.signal(-80)
    func arm(_ start:Double) { for t in [0.0,3,6] { precondition(!tick(start+t,near)) }; precondition(m.armed) }
    precondition(!tick(0,.missing) && !tick(50,far) && !m.armed)
    arm(60)
    precondition(!tick(70,far) && !tick(94,.missing) && !tick(95,near) && m.remaining == nil)
    precondition(!tick(99,far) && tick(124,far) && !tick(160,far) && !m.armed)
    arm(170)
    precondition(!tick(180,.missing) && tick(205,.missing))
    arm(210)
    precondition(!tick(360,near) && m.stale && tick(385,near))
    for t in [390.0,393,396] { precondition(!tick(t,near) && !m.armed) }
    precondition(!tick(400,far))
    arm(410)
    precondition(!tick(420,.off) && tick(445,.error))
    var short = Monitor()
    func test5(_ t: Double,_ r: Reading) -> Bool { short.update(r,now:t,limit:-70,delay:5) }
    for t in 0...2 { precondition(!test5(Double(t),.signal(-65))) }
    precondition(short.armed && !test5(3,.signal(-70)) && short.remaining == nil)
    precondition(!test5(4,far) && short.remaining == 5 && !test5(8.99,far))
    precondition(!test5(9,near) && short.remaining == nil)
    precondition(!test5(10,.missing) && !test5(14.99,far) && test5(15,far) && !test5(16,far))
    print("5-second threshold, cancellation and single trigger passed")
    var repeated = Monitor()
    for t in [0.0,1,2,155,320] { precondition(!repeated.update(near,now:t,limit:-70,delay:5,fresh:true)) }
    precondition(repeated.armed && !repeated.stale && repeated.remaining == nil)
    let fixture = Data(#"{"SPBluetoothDataType":[{"controller_properties":{"controller_state":"attrib_on"},"device_not_connected":[{"Watch":{"device_address":"TEST","device_rssi":"-55"}}]}]}"#.utf8)
    precondition(address(for:"Watch",in:fixture) == "TEST")
    precondition(address(for:"Another",in:fixture) == nil)
    precondition(decode(fixture,target:"TEST") == .signal(-55))
    precondition(decode(fixture,target:"OTHER") == .missing)
    print("Signal handling, cancellation, recovery, rearm and identity tests passed")
 }
}
