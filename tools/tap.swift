// Listen-only keyboard event tap: prints keyCode and flags of every keyDown / keyUp / flagsChanged event
// for N seconds (default 5). Use it on the client Mac to see what the KVM software actually injects.
//   swiftc tools/tap.swift -o tap && ./tap 10
// It sees every key you type while it runs: do not type anything sensitive meanwhile.
// The terminal running it needs Input Monitoring permission (System Settings > Privacy & Security).
// type: 10 = keyDown, 11 = keyUp, 12 = flagsChanged. A modifier event with kc=0 means the key code is missing.
import Cocoa
let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
let cb: CGEventTapCallBack = { _, type, ev, _ in
  let kc = ev.getIntegerValueField(.keyboardEventKeycode)
  let src = ev.getIntegerValueField(.eventSourceStateID)
  let pid = ev.getIntegerValueField(.eventSourceUnixProcessID)
  let f = String(ev.flags.rawValue, radix: 16)
  let df = DateFormatter(); df.dateFormat = "HH:mm:ss.SSS"
  print("\(df.string(from: Date())) type=\(type.rawValue) kc=\(kc) flags=0x\(f) srcState=\(src) srcPid=\(pid)"); fflush(stdout)
  return Unmanaged.passUnretained(ev)
}
guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask, callback: cb, userInfo: nil) else { print("TAP_FAIL"); exit(1) }
let src = CFMachPortCreateRunLoopSource(nil, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes); CGEvent.tapEnable(tap: tap, enable: true)
print("TAP_OK"); fflush(stdout)
let seconds: Double = CommandLine.arguments.count > 1 ? (Double(CommandLine.arguments[1]) ?? 5) : 5
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { exit(0) }
CFRunLoopRun()
