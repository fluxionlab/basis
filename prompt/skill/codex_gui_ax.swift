import ApplicationServices
import AppKit
import Foundation

func attr(_ e: AXUIElement, _ a: String) -> AnyObject? {
  var v: AnyObject?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
}
func str(_ e: AXUIElement, _ a: String) -> String { (attr(e, a) as? String) ?? "" }
func frame(_ e: AXUIElement) -> CGRect? {
  guard let p = attr(e, kAXPositionAttribute), let s = attr(e, kAXSizeAttribute) else { return nil }
  var pt = CGPoint.zero, sz = CGSize.zero
  AXValueGetValue(p as! AXValue, .cgPoint, &pt); AXValueGetValue(s as! AXValue, .cgSize, &sz)
  return CGRect(origin: pt, size: sz)
}
struct Node { let e: AXUIElement; let role: String; let title: String; let desc: String; let value: String; let rect: CGRect? }
func walk(_ e: AXUIElement, _ depth: Int, _ out: inout [Node]) {
  if depth > 40 { return }
  let n = Node(e: e, role: str(e, kAXRoleAttribute), title: str(e, kAXTitleAttribute), desc: str(e, kAXDescriptionAttribute),
               value: (attr(e, kAXValueAttribute) as? String) ?? "", rect: frame(e))
  out.append(n)
  if let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] { for k in kids { walk(k, depth + 1, &out) } }
}
func codexApp() -> AXUIElement {
  let apps = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == "com.openai.codex" || $0.localizedName == "ChatGPT" && ($0.bundleURL?.path.contains("Codex.app") ?? false) }
  guard let a = apps.first else { fputs("codex not running\n", stderr); exit(2) }
  return AXUIElementCreateApplication(a.processIdentifier)
}
func click(_ p: CGPoint) {
  for t in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap); usleep(70000)
  }
}
let args = CommandLine.arguments
let cmd = args.count > 1 ? args[1] : "dump"
let app = codexApp()
// Chromium builds its web-content tree only after an assistive client asks for it: until
// then the window is an AXWindow over an empty AXGroup, nothing is findable, and every
// launch died at "New chat" (2026-10-28: 2 nodes across 6 s of queries). Setting
// AXEnhancedUserInterface switches the renderer on about 2 s later even though the call
// reports kAXErrorNotImplemented — but only when it is set once and left alone: setting
// it on every helper call (wait_for polls every 0.3 s) kept the tree hidden for the whole
// 10 s, apparently the rapid toggling window managers do. So ask once per Codex process
// (pid + launch time), a no-op when the tree is already on (verified on Chrome 156 too).
do {
  var pid: pid_t = 0
  AXUIElementGetPid(app, &pid)
  let launched = Int(NSRunningApplication(processIdentifier: pid)?.launchDate?.timeIntervalSince1970 ?? 0)
  let marker = NSTemporaryDirectory() + "codex-gui-ax-requested-\(pid)-\(launched)"
  if !FileManager.default.fileExists(atPath: marker) {
    FileManager.default.createFile(atPath: marker, contents: nil)
    _ = AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
  }
}
var nodes: [Node] = []
if let w = attr(app, kAXFocusedWindowAttribute) ?? (attr(app, kAXWindowsAttribute) as? [AnyObject])?.first { walk(w as! AXUIElement, 0, &nodes) }
func label(_ n: Node) -> String { [n.title, n.desc, n.value].filter { !$0.isEmpty }.joined(separator: " | ") }
switch cmd {
case "dump":   // dump [minY]
  let minY = args.count > 2 ? Double(args[2])! : -1e9
  for n in nodes where !label(n).isEmpty || n.role == "AXSlider" {
    if let r = n.rect, Double(r.minY) >= minY { print("\(n.role)\t\(label(n))\t\(Int(r.minX)),\(Int(r.minY)),\(Int(r.width)),\(Int(r.height))") }
  }
case "click":  // click <substring> [role] [nth]   -> real mouse click at center of the match
  let sub = args[2]; let role = args.count > 3 ? args[3] : ""; let nth = args.count > 4 ? Int(args[4])! : 0
  let m = nodes.filter { label($0).contains(sub) && (role.isEmpty || $0.role == role) && $0.rect != nil }
  guard nth < m.count, let r = m[nth].rect else { fputs("not found: \(sub)\n", stderr); exit(1) }
  click(CGPoint(x: r.midX, y: r.midY)); print("clicked \(label(m[nth]))")
case "clickat": // clickat <substring> <fx> [role] -> click at fraction fx of the element width
  let sub = args[2]; let fx = Double(args[3])!; let role = args.count > 4 ? args[4] : ""
  guard let n = nodes.first(where: { label($0).contains(sub) && (role.isEmpty || $0.role == role) && $0.rect != nil }), let r = n.rect else { exit(1) }
  click(CGPoint(x: r.minX + r.width * fx, y: r.midY)); print("clicked")
case "hover": // hover <substring> [role]
  let sub = args[2]; let role = args.count > 3 ? args[3] : ""
  guard let n = nodes.first(where: { label($0).contains(sub) && (role.isEmpty || $0.role == role) && $0.rect != nil }), let r = n.rect else { exit(1) }
  CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: r.midX, y: r.midY), mouseButton: .left)!.post(tap: .cghidEventTap); print("hovered")
case "has":    // has <substring> [role]  -> exit 0 if present
  let sub = args[2]; let role = args.count > 3 ? args[3] : ""
  exit(nodes.contains { label($0).contains(sub) && (role.isEmpty || $0.role == role) } ? 0 : 1)
case "label":  // label <substring> [role] -> print first matching label
  let sub = args[2]; let role = args.count > 3 ? args[3] : ""
  guard let n = nodes.first(where: { label($0).contains(sub) && (role.isEmpty || $0.role == role) }) else { exit(1) }
  print(label(n))
case "settext": // settext <text> -> AXValue on the composer text area
  guard let n = nodes.first(where: { $0.role == "AXTextArea" }) else { exit(1) }
  AXUIElementSetAttributeValue(n.e, kAXFocusedAttribute as CFString, kCFBooleanTrue)
  let r = AXUIElementSetAttributeValue(n.e, kAXValueAttribute as CFString, args[2] as CFString)
  print(r == .success ? "ok" : "fail \(r.rawValue)")
default: exit(3)
}
