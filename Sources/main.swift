import AppKit
import SwiftUI

// MARK: - Self test (./build/NinjaClipy.app/Contents/MacOS/NinjaClipy --selftest)

func selfTest() -> Int32 {
    var failures = 0
    func check(_ ok: Bool, _ name: String) { if !ok { failures += 1; print("FAIL: \(name)") } else { print("ok:   \(name)") } }

    // What counts as a shot
    check(shotType(for: ["public.png"]) == "public.png", "a copied screenshot is a shot")
    check(shotType(for: ["public.tiff", "public.png"]) == "public.png", "prefers PNG over TIFF")
    check(shotType(for: ["public.tiff"]) == "public.tiff", "TIFF-only image is a shot")
    check(shotType(for: ["public.utf8-plain-text"]) == nil, "text is not a shot")
    check(shotType(for: ["public.utf8-plain-text", "public.tiff"]) == nil, "spreadsheet range (text + picture) is not a shot")
    check(shotType(for: ["public.file-url", "public.tiff"]) == nil, "Finder file copy (URL + icon) is not a shot")
    check(shotType(for: ["public.png", "org.nspasteboard.ConcealedType"]) == nil, "concealed image is skipped")

    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 3, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let tiff = rep.tiffRepresentation!
    let png = pngData(tiff, type: "public.tiff")
    check(png.map { NSBitmapImageRep(data: $0)?.pixelsWide == 4 } ?? false, "converts TIFF to PNG")
    func img(_ n: UInt8) -> Data { Data([0x89, 0x50, 0x4E, 0x47, n]) }

    // Shelf
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ninjaclipy-test-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let t0 = Date()
    var s = Shelf(dir: dir)
    let a = s.add(img(1), now: t0)
    check(a != nil, "stores a shot")
    check(s.add(img(1), now: t0) == nil, "skips the same image copied twice in a row")
    s.add(img(2), now: t0.addingTimeInterval(1))
    s.add(img(3), now: t0.addingTimeInterval(2))
    check(s.batch.count == 3, "three shots in the batch")
    let (b1, again1) = s.takeBatch()
    check(b1.map(\.bytes).count == 3 && !again1, "takes the fresh batch")
    check(b1.map { (try? Data(contentsOf: s.url($0)))?.last } == [1, 2, 3], "batch is oldest first")
    check(s.batch.isEmpty, "batch is empty after pasting")
    let (b2, again2) = s.takeBatch()
    check(b2.map(\.id) == b1.map(\.id) && again2, "pressing again re-pastes the last batch")
    s.add(img(4), now: t0.addingTimeInterval(3))
    let (b3, _) = s.takeBatch()
    check(b3.count == 1, "a new shot starts a fresh batch")
    check(s.add(img(4), now: t0.addingTimeInterval(3.5)) != nil, "same image copied again after a paste starts a new batch")
    s.forgetLast()
    check(s.add(img(4), now: t0.addingTimeInterval(3.6)) != nil, "same image after a text copy is kept")
    check(s.takeBatch().shots.count == 2, "both re-copies are in the batch")

    s.add(img(5), now: t0.addingTimeInterval(4))
    let five = s.batch[0]
    s.drop([five.id]); s.forgetDropped()
    check(s.batch.isEmpty && !FileManager.default.fileExists(atPath: s.url(five).path), "dropping deletes the shot")
    check(s.add(img(5), now: t0.addingTimeInterval(5)) != nil, "a dropped image can be copied again")

    // Survives a relaunch; a stray file is cleaned up.
    try? Data([0]).write(to: dir.appendingPathComponent("stray.png"))
    s = Shelf(dir: dir)
    check(s.shots.count == 7 && s.batch.count == 1, "shelf survives a relaunch")
    check(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("stray.png").path), "removes stray files")
    check(s.used.isEmpty && s.bundle.count == 1, "remembers the bundle across a relaunch")

    s.expire(now: t0.addingTimeInterval(shotLifetime + 2.5))
    check(s.shots.count == 4, "expires shots after 24 hours")
    s.expire(now: t0.addingTimeInterval(shotLifetime * 3))
    check(s.shots.isEmpty && s.takeBatch().shots.isEmpty, "nothing left to paste once all expired")
    check(((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".png") }.isEmpty,
          "expired files are deleted")

    check(s.add(Data(count: maxShotBytes + 1)) == nil, "skips an image over the size cap")
    for i in 0..<(maxShots + 5) { s.add(Data([0x89, UInt8(i % 256), UInt8(i / 256)])) }
    check(s.shots.count == maxShots, "caps the shelf at \(maxShots) shots")

    // Names, repeats and what comes next
    let day = Date(timeIntervalSince1970: 1_797_990_128)
    let one = shotName(day, taken: [])
    check(one.hasPrefix("Screenshot 20") && one.hasSuffix(".png") && one.contains(" at "), "names a shot like macOS does")
    check(shotName(day, taken: [one]) != one, "two shots in one second get two names")
    let dir2 = dir.appendingPathComponent("two")
    let q = Shelf(dir: dir2)
    q.add(img(1), now: day); q.add(img(2), now: day)
    check(q.next.shots.count == 2 && q.batch.count == 2, "looking at what's next takes nothing")
    check(!q.next.again, "a fresh batch is not asked about")
    _ = q.takeBatch(for: "a")
    check(q.bundle.isEmpty && q.next.again && q.next.shots.count == 2, "a paste empties the bundle, and the shots can be pasted again")
    _ = q.takeBatch(for: "b")
    check(q.bundle.isEmpty && q.next.again && q.next.shots.count == 2, "pasting again leaves it at that")
    let q2 = Shelf(dir: dir2)
    check(q2.bundle.isEmpty && q2.next.again && q2.next.shots.count == 2, "remembers the last paste across a relaunch")
    q.add(img(3), now: day)
    check(!q.next.again && q.next.shots.count == 1, "a new shot ends the offer to paste again")
    q.drop(q.bundle)
    check(q.next.shots.isEmpty, "and it doesn't come back")
    let old = #"{"shots":[{"id":"9-A","date":800000000,"bytes":5}],"lastBatch":["9-A"]}"#
    let dir3 = dir.appendingPathComponent("three")
    try? FileManager.default.createDirectory(at: dir3, withIntermediateDirectories: true)
    try? Data(old.utf8).write(to: dir3.appendingPathComponent("shelf.json"))
    try? img(9).write(to: dir3.appendingPathComponent("9-A.png"))
    check(Shelf(dir: dir3).shots.first?.file == "9-A.png" && Shelf(dir: dir3).bundle == ["9-A"], "reads a shelf written by 0.4")
    let was10 = #"{"shots":[{"id":"9-A","date":800000000,"pastedAt":800000001,"bytes":5}],"bundle":["9-A"],"pasted":true}"#
    try? Data(was10.utf8).write(to: dir3.appendingPathComponent("shelf.json"))
    let up = Shelf(dir: dir3)
    check(up.bundle.isEmpty && up.next.again && up.next.shots.count == 1, "a bundle pasted in 1.0 is cleared, and can be pasted again")

    // Picking on the shelf
    let k = Shelf(dir: dir.appendingPathComponent("five"))
    for i in 1...4 { k.add(img(UInt8(i)), now: day.addingTimeInterval(Double(i))) }
    let all = k.shots.map(\.id)
    k.toggle(all[1])
    check(k.next.shots.map(\.id) == [all[0], all[2], all[3]], "clicking a shot in the bundle takes it out")
    _ = k.takeBatch(for: "a")
    check(k.next.again && k.next.shots.count == 3 && k.batch.isEmpty, "a shot left out doesn't turn up in the next paste")
    k.add(img(5), now: day.addingTimeInterval(5))
    check(k.next.shots.count == 1, "the next copy starts a new bundle")
    k.toggle(all[2]); k.toggle(all[0])
    check(k.next.shots.map(\.id) == [all[0], all[2], k.shots[4].id], "old shots join it, still oldest first")
    k.add(img(6), now: day.addingTimeInterval(6))
    check(k.next.shots.count == 4, "a new copy joins a picked bundle")
    check(Shelf(dir: dir.appendingPathComponent("five")).bundle.count == 4, "picks survive a relaunch")
    let sent = k.takeBatch(for: "a").shots.map(\.id)
    k.toggle(all[1]); k.toggle(all[1])
    check(k.next.again && k.next.shots.map(\.id) == sent, "clicking a shot in and out again leaves the last paste on offer")
    k.pick(sent)
    check(!k.next.again && k.next.shots.map(\.id) == sent, "picking what was just pasted is meant")
    _ = k.takeBatch(for: "a")
    k.add(img(7), now: day.addingTimeInterval(7))
    k.giveBack([sent[3]])
    check(Set(k.bundle) == [sent[3], k.shots[6].id], "a shot copied during an interrupted paste stays in")
    k.pick([])
    check(k.next.shots.isEmpty, "nothing picked, nothing pasted")
    check([ShelfFilter.all, .unused, .pastedInto("a"), .takenIn("x")].map { f in k.shots.filter(f.keeps).count } == [7, 3, 4, 0], "filters the shelf")

    // Deleting, and taking it back
    let u = Shelf(dir: dir.appendingPathComponent("seven"))
    for i in 1...4 { u.add(img(UInt8(i)), now: day.addingTimeInterval(Double(i))) }
    let four = u.shots.map(\.id)
    u.drop([four[1]]); u.drop([four[3], four[0]])
    check(u.shots.map(\.id) == [four[2]] && u.bundle == [four[2]], "deleting takes shots off the shelf and out of the bundle")
    u.undrop()
    check(u.shots.map(\.id) == [four[0], four[2], four[3]] && Set(u.bundle) == [four[0], four[2], four[3]], "⌘Z brings back the last ones deleted, in their place and picked")
    u.undrop()
    check(u.shots.map(\.id) == four && u.bundle == four && !u.canUndrop, "and again for the ones before")
    check(u.shots.allSatisfy { FileManager.default.fileExists(atPath: u.url($0).path) }, "pictures and all")
    u.drop([four[0]]); u.pick([four[2]]); u.undrop()
    check(u.shots.count == 4 && u.bundle == [four[2]], "what you picked since stays picked")
    let gone = u.url(u.shots[0])
    u.drop([four[3]]); u.drop([four[0]]); u.expire(now: day.addingTimeInterval(shotLifetime + 1.5))
    check(!FileManager.default.fileExists(atPath: gone.path) && u.canUndrop, "a deleted shot doesn't outlive its 24 hours")
    u.undrop()
    check(u.shots.map(\.id) == Array(four[1...]) && !u.canUndrop, "and the younger ones can still come back")
    u.drop([four[1]])
    let left = u.dir.appendingPathComponent(u.shots[0].file)
    u.clear()
    check(!u.canUndrop && u.shots.isEmpty && !FileManager.default.fileExists(atPath: left.path)
          && ((try? FileManager.default.contentsOfDirectory(atPath: u.dir.path)) ?? []).filter { $0.hasSuffix(".png") }.isEmpty, "deleting everything is for good")
    u.add(img(1), now: day); _ = u.takeBatch(for: "a"); u.clearBundle()
    check(u.next.shots.isEmpty && u.shots.count == 1, "clearing the bundle keeps the shots, and offers nothing to paste again")

    // Clipboard put back as it was
    let pb = NSPasteboard(name: .init("ninjaclipy-test-\(UUID().uuidString)"))
    pb.clearContents()
    let mixed = NSPasteboardItem()
    mixed.setString("hello", forType: .string); mixed.setData(Data([1, 2]), forType: .init("com.example.x"))
    pb.writeObjects([mixed])
    let copy = ClipboardCopy(pb)
    pb.clearContents(); pb.setString("batch", forType: .string)
    copy?.restore(to: pb)
    check(pb.string(forType: .string) == "hello" && pb.data(forType: .init("com.example.x")) == Data([1, 2]), "puts the clipboard back")
    check(ClipboardCopy(pb, limit: 3) == nil, "leaves a huge clipboard alone")
    pb.releaseGlobally()

    func hk(_ on: Bool, _ p: [Int]) -> [String: Any] { ["enabled": on, "value": ["parameters": p.map { NSNumber(value: $0) }]] }
    check(MacKeys.describe(hk(true, [52, 21, 1_179_648])) == "⇧⌘4", "reads a Mac shortcut")
    check(MacKeys.describe(hk(false, [52, 21, 1_179_648])) == "Off" && MacKeys.describe(nil) == nil, "reads one that's off or never set")

    // Shortcuts
    check(KeyCombo.paste.text == "⌥⌘V", "writes a shortcut the Mac way")
    check(KeyCombo(code: 9, flags: [.command, .option]) == .paste, "records ⌥⌘V")
    check(KeyCombo(code: 9, flags: [.option]) == nil && KeyCombo(code: 9, flags: [.shift]) == nil && KeyCombo(code: 9, flags: [.command]) == nil, "refuses keys people type with")
    check(KeyCaps.caps("⌃⇧⌘4") == ["⌃", "⇧", "⌘", "4"] && KeyCaps.caps("⌘Space") == ["⌘", "Space"], "splits a shortcut into keycaps")

    // Popups stay on screen, off the text box, and by the pointer
    let scr = NSRect(x: 0, y: 0, width: 1000, height: 800), sz = NSSize(width: 300, height: 200)
    let low = NSRect(x: 300, y: 40, width: 400, height: 60), high = NSRect(x: 300, y: 700, width: 400, height: 60)
    check(popupFrame(size: sz, box: low, visible: scr).minY > low.maxY, "popup sits above the text box")
    check(popupFrame(size: sz, box: high, visible: scr).maxY < high.minY, "or below it when there's no room")
    for p in [NSPoint(x: 5, y: 5), NSPoint(x: 995, y: 795), NSPoint(x: 995, y: 5), NSPoint(x: 500, y: 400)] {
        let f = popupFrame(size: sz, point: p, visible: scr)
        check(scr.contains(f) && !f.contains(p), "popup by \(p) is on screen and not under the pointer")
    }
    check(popupFrame(size: sz, visible: scr).maxX == 984, "no spot: bottom right")
    let mid = popupFrame(size: sz, center: true, visible: NSRect(x: 0, y: 80, width: 1000, height: 700))
    check(mid.midX == 500 && mid.minY > 80 && mid.minY < 120, "bottom center: in the middle, just above the Dock")
    check(Stage.moved(NSRect(x: 5000, y: 0, width: 1200, height: 500), to: scr) == NSRect(x: 0, y: 150, width: 1000, height: 500), "a window follows you to another screen, and fits it")

    // Setup turns its own pages
    func turn(_ sheets: [(CGFloat, CGFloat)], _ was: SetupPage = .plus, partly: Bool = false, refused: Bool = false) -> SetupPage {
        SetupPage.now(sheets: sheets.map { CGSize(width: $0.0, height: $0.1) }, was: was, partly: partly, refused: refused)
    }
    let locks: (CGFloat, CGFloat) = (540, 915), password: (CGFloat, CGFloat) = (260, 321)
    check(turn([(540, 338)]) == .thisOne && turn([locks]) == .locks && turn([(459, 341)]) == .apps, "tells System Settings' dialogs apart")
    check(turn([locks, password], .locks) == .allow && turn([password, locks], .locks) == .allow && turn([password], .apps) == .takeOff && turn([(459, 341), password], .apps) == .apps && turn([(459, 420), password], .apps) == .apps, "knows what the password is for")
    check(turn([], .thisOne) == .plus && turn([], .takeOff) == .again && turn([], .again) == .again, "off the list: add it again")
    check(turn([], .takeOff, partly: true) == .remove && turn([], partly: true) == .remove && turn([(540, 338)], .remove) == .thisOne, "still on the list: take it off first")
    check(turn([], .takeOff, refused: true) == .remove && turn([password], .remove, refused: true) == .takeOff && turn([], .remove) == .again, "password canceled: take it off, then add it again")
    check(turn([], refused: true) == .plus && turn([], .thisOne, refused: true) == .plus, "first time round: just add it")
    check(turn([(540, 338)], .flip) == .flip && turn([password], .flip) == .flip, "older macOS has one page")
    check(turn([], .apps) == .again && turn([], .apps, refused: true) == .remove, "Choose Apps with nothing picked: start over")
    check(AppsPicture.pointer(2.2, [(0.6, CGPoint(x: 1, y: 1)), (2.2, CGPoint(x: 9, y: 9))]) == CGPoint(x: 9, y: 9), "the pointer is on the button when it clicks")
    let g3 = GuideModel()
    g3.page = .apps
    g3.always = Set(AgentApp.here.dropLast().map(\.id))
    let early = g3.allSet
    g3.always = Set(AgentApp.here.map(\.id))
    check(!early && g3.allSet, "Click Done only once every app is on Always")
    let small = NSSize(width: 100, height: 80)
    check(Stage.fitted(NSRect(x: 900, y: -50, width: 300, height: 20), atLeast: small, in: scr) == NSRect(x: 700, y: 0, width: 300, height: 80), "a remembered window stays on screen and never too small")

    // Looking through shots
    let abcd = ["a", "b", "c", "d"]
    check(step(abcd, from: "d", by: 1) == "a" && step(abcd, from: "a", by: -1) == "d" && step([], from: "a", by: 1) == nil, "arrows go round")
    check(flipThrough("b", showing: abcd, picked: ["b", "d"]) == ["b", "d"] && flipThrough("a", showing: abcd, picked: ["b"]) == abcd, "arrows stay in the picked shots, or go through all")
    check(range(abcd, from: "c", to: "a") == ["a", "b", "c"] && range(abcd, from: nil, to: "b") == ["b"] && range(abcd, from: "gone", to: "b") == ["b"], "⇧-click picks a run")

    // Links and Raycast
    check(Command(URL(string: "ninjaclipy://shelf")!) == .shelf && Command(URL(string: "ninjaclipy://CLEAR/")!) == .clear && Command(URL(string: "ninjaclipy://clear-bundle")!) == .clearBundle, "reads our links")
    check(Command(URL(string: "ninjaclipy://nope")!) == nil && Command(URL(string: "https://shelf")!) == nil, "ignores others")
    check(Launcher.sender() == nil, "no launcher, no trust")
    let helper = Process()
    helper.executableURL = URL(fileURLWithPath: "/usr/bin/true")
    try? helper.run(); helper.waitUntilExit()
    check(Launcher.launcher(behind: helper.processIdentifier) { $0 == Launcher.raycast } == Launcher.raycast, "Raycast's helper has already quit: still Raycast")
    check(Launcher.launcher(behind: helper.processIdentifier) { _ in false } == nil, "but not without a launcher running")
    check(Launcher.launcher(behind: 1) { _ in true } == nil, "a sender that's still there has to be one")
    let ctx = URLComponents(url: Raycast.importURL(v2: true)!, resolvingAgainstBaseURL: false)?.queryItems?.first?.value ?? ""
    check((try? JSONSerialization.jsonObject(with: Data(ctx.utf8)) as? [[String: String]])?.map { $0["link"] } == ["ninjaclipy://paste", "ninjaclipy://zoom", "ninjaclipy://shelf", "ninjaclipy://settings", "ninjaclipy://clear-bundle", "ninjaclipy://clear"], "hands Raycast its commands")

    // Only what's missing from the prompt
    func miss(_ a: [String], _ copied: Bool = false) -> String { let m = Prompt.missing(["1.png", "2.png", "3.png"], attached: a, newestCopied: copied); return "\(m.paste)\(m.twin)" }
    check(miss([]) == "[0, 1, 2]false", "an empty prompt gets them all")
    check(miss(["1.png", "Remove 1.png", "other.png"]) == "[1, 2]false" && miss(["Remove 1.png", "2.png", "3.png"]) == "[]false", "only the ones that aren't there")
    check(miss(["11.png"]) == "[0, 1, 2]false" && miss(["Remove 1798_1.png"]) == "[1, 2]false", "a longer name isn't the same shot, unless it's a number in front")
    check(miss(["image.png"], true) == "[0, 1]true" && miss(["image.png"]) == "[0, 1, 2]false", "leaves out the shot ⌘V put there")
    check(miss(["image.png", "3.png"], true) == "[0, 1]false" && miss(["image.png", "1.png", "2.png"], true) == "[]true", "and only that one")
    check(Prompt.isPicture("Remove Screenshot 2026.PNG") && !Prompt.isPicture("Send"), "knows a picture's name")
    let fl = Flipper(abcd, at: "a")
    fl.go(-1)
    check(fl.at == "d" && fl.nudge == -1, "an arrow moves on and gives a little")

    // The pen
    let big = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    big.size = NSSize(width: 200, height: 100)  // Retina
    let blank = big.representation(using: .png, properties: [:])!
    let line = Stroke(points: (0...20).map { CGPoint(x: 0.1 + 0.04 * Double($0), y: 0.25) })
    let inked = Pen.draw([line], on: blank).flatMap(NSBitmapImageRep.init(data:))
    check(inked?.pixelsWide == 400 && inked?.size.width == 200, "a drawn shot keeps its size")
    check((inked?.colorAt(x: 200, y: 50)?.redComponent ?? 0) > 0.8 && (inked?.colorAt(x: 200, y: 150)?.alphaComponent ?? 1) == 0, "the line goes where it was drawn")
    let pdir = dir.appendingPathComponent("six"), pn = Shelf(dir: pdir)
    pn.add(blank, now: day); pn.add(img(2), now: day.addingTimeInterval(1))
    let pid = pn.shots[0].id
    pn.draw([line], on: pid); pn.finishDrawings()
    check(pn.shots.count == 2 && pn.shots[0].file.hasSuffix(" drawn.png") && FileManager.default.fileExists(atPath: pn.originalURL(pn.shots[0]).path), "drawing keeps one shot, and the untouched picture")
    check(Shelf(dir: pdir).shots[0].drawing == [line], "a drawing survives a relaunch")
    _ = pn.takeBatch(for: "a")
    pn.draw([line, line], on: pid); pn.finishDrawings()
    check(pn.next.shots.map(\.id) == [pid] && !pn.next.again && pn.shots[0].file.hasSuffix(" drawn 2.png"), "drawing on a pasted shot makes it new again")
    check(FileManager.default.fileExists(atPath: pdir.appendingPathComponent((pn.shots[0].original as NSString).deletingPathExtension + " drawn.png").path), "the version that was sent stays")
    _ = pn.takeBatch(for: "a")
    var was = pn.before(pid)!
    pn.draw([line], on: pid); pn.settle(&was); pn.finishDrawings()
    pn.undo(was); pn.finishDrawings()
    check(pn.shots[0].drawing == [line, line] && pn.bundle.isEmpty && pn.next.again && pn.next.shots.map(\.id) == [pid] && pn.shots[0].usedIn == ["a"] && pn.shots[0].file.hasSuffix(" drawn 2.png"), "undoing puts everything back, the next paste too")
    let other = pn.shots[1].id
    pn.pick([other]); was = pn.before(pid)!
    pn.draw([], on: pid); pn.settle(&was)
    check(pn.bundle == [other, pid], "clearing one that was sent puts the clean one in")
    check(pn.shots[0].file == pn.shots[0].original && (try? Data(contentsOf: pn.url(pn.shots[0]))) == blank, "clearing the drawing brings it back as it was")
    pn.draw([line], on: pid); pn.drop([pid]); pn.undrop()
    check(pn.shots[0].hasDrawing && pn.shots[0].file.contains(" drawn"), "a drawing not finished yet comes back with its shot")
    pn.clear()
    check(((try? FileManager.default.contentsOfDirectory(atPath: pdir.path)) ?? []).filter { $0.hasSuffix(".png") }.isEmpty, "deleting takes both pictures")

    // Half size
    check(Lean.size(1798, 1504, dpi: 144).map { [$0.w, $0.h] } == [899, 752] && Lean.size(1798, 1504, dpi: 72) == nil && Lean.size(600, 400, dpi: 144) == nil, "halves Retina shots, unless they're small")
    let wide = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 800, bitsPerSample: 8, samplesPerPixel: 4,
                                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    wide.size = NSSize(width: 600, height: 400)
    let ln = Shelf(dir: dir.appendingPathComponent("eight"))
    ln.add(wide.representation(using: .png, properties: [:])!, now: day)
    let full = ln.url(ln.shots[0])
    func halve() { let done = DispatchSemaphore(value: 0); Task.detached { await Lean.make([full]); done.signal() }; done.wait() }
    check(Lean.url(full) == full, "no copy yet: the picture itself")
    halve()
    let lean = Lean.url(full)
    check(lean != full && lean.lastPathComponent == full.lastPathComponent && NSBitmapImageRep(data: (try? Data(contentsOf: lean)) ?? Data())?.pixelsWide == 600, "a half-size copy with the same name")
    try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)], ofItemAtPath: full.path)
    check(Lean.url(full) == full, "a picture that changed needs a new copy")
    check(Lean.start([full], full: false)() == [lean], "a drag takes the half-size copy")
    check(Lean.start([full], full: true)() == [full], "or the picture itself, if Settings says full size")
    halve(); ln.clear()
    check(!FileManager.default.fileExists(atPath: lean.path), "deleting takes the copy too")

    // Without the permission: the paste shortcut shows the bundle to drag, and leaves the clipboard alone
    _ = NSApplication.shared
    let deny = dir.appendingPathComponent("permission")
    try? Data("none".utf8).write(to: deny)
    setenv("NINJACLIPY_PERMISSION", deny.path, 1)
    check(!PastePermission.ready, "no permission")
    let np = AppDelegate()
    np.shelf = Shelf(dir: dir.appendingPathComponent("nine"))
    np.statusItem = NSStatusBar.system.statusItem(withLength: 0)
    let clip = NSPasteboard.general.changeCount
    np.lastCount = clip
    let here = NSRunningApplication.current
    np.track(here)
    np.shelf.add(img(1)); np.shelf.add(img(2))
    func paste() -> String { let m = NSMenu(); np.fill(m); return m.items[0].title }
    check(paste() == "Show 2 Shots to Drag", "the menu says what it does")
    np.pasteBatch()  // the shortcut, in whatever app is in front
    check(np.popup.staying && np.shelf.batch.count == 2, "the bundle stays up until it's dragged")
    np.bundleDragged(); np.popup.hideNow()
    check(!np.popup.staying && np.shelf.batch.isEmpty && np.shelf.next.again && paste() == "Show 2 Shots to Drag", "a drag empties the bundle")
    np.showToDrag(here)
    check(np.popup.staying && np.shelf.batch.isEmpty, "pressing again shows the same shots")
    np.shelf.clear(); np.showCount()
    check(!np.popup.staying, "deleting them closes it")
    check(NSPasteboard.general.changeCount == clip, "the clipboard was never touched")
    check(PopupContent.dragHint(1) == "Drag this shot into your chat" && PopupContent.alreadyPasted(2) == "You already pasted these 2 shots", "says what to do")
    NSStatusBar.system.removeStatusItem(np.statusItem)
    check(Side.allCases == [.paste, .drag] && Side.allCases.allSatisfy { Bundle.main.url(forResource: $0.video, withExtension: "mp4") != nil && NSImage(named: $0.video) != nil && NSImage(named: $0.pill) != nil }, "both pills have their picture and video")

    // A one-at-a-time paste that stopped halfway
    let g = Shelf(dir: dir.appendingPathComponent("four"))
    for i in 1...3 { g.add(img(UInt8(i)), from: "com.example.a", now: day) }
    let went = g.takeBatch(for: "x").shots
    g.giveBack(went.dropFirst().map(\.id))
    check(g.batch.map(\.id) == went.dropFirst().map(\.id), "shots that didn't go in are ready again")
    _ = g.takeBatch(for: "y")
    check(g.shots.map { $0.usedIn ?? [] } == [["x"], ["y"], ["y"]], "remembers where each shot was pasted")
    check(Shelf(dir: dir.appendingPathComponent("four")).shots.first?.app == "com.example.a", "remembers which app a shot came from")
    return failures == 0 ? 0 : 1
}

if CommandLine.arguments.contains("--selftest") { exit(selfTest()) }
if CommandLine.arguments.contains("--refused") { exit(PastePermission.refusedNow ? 0 : 1) }

/// Dev check: draws the windows and popups to PNGs (`--render-ui <folder>`).
if let i = CommandLine.arguments.firstIndex(of: "--render-ui"), i + 1 < CommandLine.arguments.count {
    _ = NSApplication.shared
    let d = AppDelegate()
    func draw(_ v: NSView, _ size: NSSize, _ name: String) {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: size), styleMask: [.titled], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: CommandLine.arguments.contains("--dark") ? .darkAqua : .aqua)
        w.contentView = v
        w.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1] + "/" + name))
    }
    func popup(_ c: PopupContent, _ name: String) {
        let v = NSHostingView(rootView: PopupView(c: c, flip: Flipper(c.shots.map(\.path), at: c.shots.isEmpty ? nil : c.shots[c.start].path), close: {}, act: {}, open: { _ in }, toggle: { _ in }, drag: { _, _ in }))
        draw(v, v.fittingSize, name)
    }
    for (p, n) in [(WelcomeModel.Page.choose, "choose"), (.done, "done"), (.drag, "drag")] {
        d.welcome.model.page = p
        draw(NSHostingView(rootView: d.welcome.view()), WelcomeView.size, "welcome-\(n).png")
    }
    draw(NSHostingView(rootView: WelcomeView(model: WelcomeModel(), allow: {}, done: { _ in }, login: true, asked: true)), WelcomeView.size, "welcome-copied.png")
    for p in SetupPage.allCases {
        let g = GuideModel()
        g.page = p
        draw(NSHostingView(rootView: GuideCard(model: g, close: {})), GuideCard.size, "guide-\(p.rawValue).png")
        draw(NSHostingView(rootView: SetupPicture(page: p)), SetupPicture.size, "setup-\(p.rawValue).png")
    }
    let ended = GuideModel()
    ended.page = .apps
    ended.always = Set(AgentApp.all.map(\.id))
    draw(NSHostingView(rootView: GuideCard(model: ended, close: {})), GuideCard.size, "guide-apps-done.png")
    for t in [1, 4.3, 5.3, 6, 6.8, 15.7, 19.3] { draw(NSHostingView(rootView: AppsPicture(moves: false, frozen: t).background(Color(white: 0.15))), SetupPicture.size, "apps-\(t).png") }
    let sm = ShelfModel()
    let some = Shelf(dir: shelfDir())
    for t in Tab.allCases {
        sm.tab = t
        for (n, size) in [("", MainWindow.size), ("-big", NSSize(width: 1700, height: 1050)), ("-tiny", NSSize(width: 1024, height: 640))] {
            draw(NSHostingView(rootView: MainView(model: sm, shelf: some, app: d)), size, "\(t)\(n).png")
        }
    }
    sm.tab = .shelf
    draw(NSHostingView(rootView: ViewerView(model: ViewerModel(), flip: Flipper(some.shots.map(\.id), at: some.shots.last?.id), shelf: some, toggle: { _ in }, draw: { _, _ in }, close: {})), NSSize(width: 1400, height: 900), "big.png")
    do { let v = NSHostingView(rootView: DeleteAll(count: 5, cancel: {}, delete: {})); draw(v, v.fittingSize, "delete-all.png") }
    let urls = some.shots.suffix(3).map(some.url)
    popup(PopupContent(shots: Array(urls.suffix(1)), prunable: true, keys: "⌥⌘V"), "popup-new.png")
    popup(PopupContent(shots: urls, prunable: true, keys: "⌥⌘V"), "popup-bundle.png")
    for s in ["small", "medium", "large"] {
        Prefs.d.setVolatileDomain(["popupSize": s], forName: UserDefaults.argumentDomain)
        popup(PopupContent(shots: urls, start: min(1, urls.count - 1), prunable: true, keys: "⌥⌘V"), "popup-\(s).png")
    }
    d.shelf = some
    d.statusItem = NSStatusBar.system.statusItem(withLength: 0)
    for (can, name) in [(true, "paste"), (false, "drag")] {
        d.canPaste = can
        let m = NSMenu()
        d.fill(m)
        print(name + ": " + m.items.map { $0.isSeparatorItem ? "———" : $0.title }.joined(separator: " | "))
    }
    popup(.again(3, keys: "⌥⌘V"), "popup-again.png")
    for (s, n) in [("small", ""), ("large", "-large")] {
        Prefs.d.setVolatileDomain(["popupSize": s], forName: UserDefaults.argumentDomain)
        popup(PopupContent(shots: urls, prunable: true, note: PopupContent.dragHint(urls.count)), "popup-drag\(n).png")
        popup(PopupContent(shots: urls, note: PopupContent.alreadyPasted(urls.count)), "popup-drag-again\(n).png")
    }
    popup(PopupContent(title: "NinjaClipy lost its permission to paste", detail: "You can still drag your screenshots in. To paste them again, fix the permission.", action: "Fix Permission"), "popup-lost.png")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
