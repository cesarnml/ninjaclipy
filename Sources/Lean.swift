import AppKit

// MARK: - Half-size copies, for agents

/// A model is charged for a picture by its width and height. A Retina screenshot has twice the dots each way that you saw
/// on screen, so at half that an agent still reads the text. A selection can take a third of the tokens or less.
/// Bigger shots save less, since Claude's app shrinks anything wider than 2000 dots itself.
/// The copies have the names of the originals, since that's how a paste knows what's in the prompt already.
enum Lean {
    /// The agents. Anywhere else, Finder for one, a shot goes in as it was copied.
    static func wanted(_ bid: String) -> Bool { !Prefs.fullSize && Prompt.readable.contains(bid) }

    /// Up to this many dots a picture costs next to nothing, and a smaller one gets hard to read.
    static let enough = 400_000

    static func dir(for shelf: URL) -> URL { shelf.appendingPathComponent("Half", isDirectory: true) }
    private static func place(_ u: URL) -> URL { dir(for: u.deletingLastPathComponent()).appendingPathComponent(u.lastPathComponent) }
    private static func changed(_ u: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date }

    /// The copy if there's one of the picture as it is now, otherwise the picture itself.
    static func url(_ u: URL) -> URL {
        let small = place(u)
        guard let a = changed(small), let b = changed(u), abs(a.timeIntervalSince(b)) < 0.001 else { return u }
        return small
    }

    /// Makes the copies that aren't there yet, side by side and off the main thread.
    static func make(_ urls: [URL]) async {
        await withTaskGroup(of: Void.self) { g in
            for u in urls where url(u) == u { g.addTask(priority: .userInitiated) { make(u) } }
        }
    }

    /// For a drag: starts on the copies, and gives back what to drag once it's time, waiting for them if need be.
    /// Where a drag will land isn't known when it starts, so `bid` is the app in front.
    static func start(_ urls: [URL], for bid: String?) -> () -> [URL] {
        guard let bid, wanted(bid) else { return { urls } }
        let done = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) { await make(urls); done.signal() }
        return { _ = done.wait(timeout: .now() + 2); return urls.map(url) }
    }

    private static func make(_ u: URL) {
        guard let date = changed(u), let data = try? Data(contentsOf: u), let half = halved(data) else { return }
        let to = place(u), fm = FileManager.default
        try? fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Dated like the original, which is how `url` knows it's a copy of that and not of an earlier drawing.
        guard (try? half.write(to: to, options: .atomic)) != nil else { return }
        try? fm.setAttributes([.modificationDate: date], ofItemAtPath: to.path)
    }

    /// Pure: the size to paste at, or nil to leave it alone. Only Retina shots, which say 144 dots per inch, have dots to spare.
    static func size(_ w: Int, _ h: Int, dpi: Double) -> (w: Int, h: Int)? {
        guard dpi >= 143, w * h > enough else { return nil }
        let k = 72 / dpi
        return (max(1, Int((Double(w) * k).rounded())), max(1, Int((Double(h) * k).rounded())))
    }

    static func halved(_ png: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(png as CFData, nil), let image = CGImageSourceCreateImageAtIndex(src, 0, nil),
              let dpi = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])?[kCGImagePropertyDPIWidth] as? Double,
              let to = size(image.width, image.height, dpi: dpi) else { return nil }
        let space = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: to.w, height: to.h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: to.w, height: to.h))
        guard let out = c.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, out, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}
