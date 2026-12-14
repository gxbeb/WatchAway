import AppKit

// Compile with -D TIMING_TEST. No Bluetooth, keyboard input or lock request.
@main @MainActor struct TimingTests {
    static func main(){
        precondition(CommandLine.arguments.contains("--observe"))
        UserDefaults.standard.setVolatileDomain(["delay":5,"limit":-70,"enabled":true,"watchID":UUID().uuidString],forName:UserDefaults.argumentDomain)
        let names = ["Phone","Watch 9","A’s Apple\u{00a0}Watch","AppleWatch Ultra"," Watch","Watchtower","My custom name"]
        let samples = names.enumerated().map { Candidate(id:UUID(),name:$0.element,signal:-60+$0.offset) }
        precondition(Candidate.visible(samples,likelyOnly:true).map(\.name) == [names[4],names[3],names[2],names[1]])
        precondition(Candidate.visible(samples,likelyOnly:false).map(\.name) == names)
        precondition(Candidate.visible([samples[0]],likelyOnly:true).isEmpty)
        print("Watch filter, signal order, empty state and all devices passed")
        let command = SessionLock.command()
        precondition(command.eventClass == 0x61657674 && command.eventID == 0x73636c6b)
        let m = Model()
        precondition(m.delay == 5 && m.limit == -70 && m.enabled)
        func feed(_ r:Reading) { m.reading = r; m.evaluate(r,fresh:r.value != nil) }
        for _ in 0..<3 { feed(.signal(-60)) }
        precondition(m.monitor.armed)
        feed(.signal(-74))
        precondition(m.monitor.remaining == 5)
        RunLoop.main.run(until:Date().addingTimeInterval(1.2))
        precondition(m.monitor.remaining == 4)
        feed(.signal(-70))
        precondition(m.monitor.armed && m.monitor.remaining == nil)
        let start = m.now
        feed(.missing)
        while m.monitor.armed && m.now - start < 6 {
            RunLoop.main.run(until:Date().addingTimeInterval(0.01))
        }
        let elapsed = m.now-start
        print("Canceled first departure and triggered second after",elapsed,m.note)
        precondition(elapsed >= 5 && elapsed < 5.5 && m.note.hasPrefix("Would have locked"))
        for _ in 0..<3 { feed(.signal(-60)) }
        precondition(m.monitor.armed)
        feed(.missing)
        m.suspend()
        precondition(!m.monitor.armed && m.countdown?.isValid != true && m.nextScan?.isValid != true)
    }
}
