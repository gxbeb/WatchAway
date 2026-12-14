import AppKit

enum SessionLock {
    static let eventClass:AEEventClass = 0x61657674 // aevt
    static let eventID:AEEventID = 0x73636c6b // sclk
    static var target:NSAppleEventDescriptor { NSAppleEventDescriptor(bundleIdentifier:"com.apple.loginwindow") }
    static func permission(ask:Bool) -> OSStatus {
        AEDeterminePermissionToAutomateTarget(target.aeDesc,eventClass,eventID,ask)
    }
    static func command() -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(eventClass:eventClass,eventID:eventID,targetDescriptor:target,returnID:-1,transactionID:0)
    }
    static func send() throws {
        _ = try command().sendEvent(options:[.noReply,.neverInteract],timeout:1)
    }
}
