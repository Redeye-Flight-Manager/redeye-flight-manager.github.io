import SwiftUI
import UIKit

/// The satellite view of the world: holds the day and night pictures and turns them into the image that sits
/// under the map, for whichever way the map is turned. The last image is kept, so nothing is worked out
/// again until the map moves or the sun has.
final class EarthLayer {
    private(set) var day: EarthTexture?
    private(set) var night: EarthTexture?
    private var key = ""
    private var image: CGImage?

    var ready: Bool { day != nil }

    func set(day: EarthTexture?, night: EarthTexture?) {
        self.day = day
        self.night = night
        key = ""
    }

    /// Reads one of the world pictures that ship inside the app into plain bytes.
    static func texture(_ name: String) -> EarthTexture? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg") ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Data"),
              let picture = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        let w = picture.width, h = picture.height
        guard w > 0, h > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? EarthTexture(width: w, height: h, rgba: bytes) : nil
    }

    /// The satellite layer for one position of the map. `scale` is how many dots of picture make one point
    /// of screen: 1 while the map is moving, more when it is still.
    func picture(lat: Double, lon: Double, zoom: Double, flat: Bool, size: CGSize, scale: Double, time: Double) -> CGImage? {
        guard let day, size.width > 4, size.height > 4 else { return nil }
        let sun = Geo.sun(at: time)
        let where_ = Geo.latLon(sun)
        // the sun is taken as standing still until it has moved half a degree
        let wanted = "\(flat) \(Int(lat * 200)) \(Int(lon * 200)) \(Int(zoom * 500)) \(Int(size.width)) \(Int(size.height)) \(scale) \(Int(where_.lat * 2)) \(Int(where_.lon * 2))"
        if wanted == key, let image { return image }
        let w = Int(Double(size.width) * scale), h = Int(Double(size.height) * scale)
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let base = context.data else { return nil }
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        let pr = Projector(lat: lat, lon: lon, zoom: zoom, width: Double(size.width), height: Double(size.height), flat: flat)
        let night = self.night
        // the rows are shared out among the phone's processor cores
        let bands = max(1, min(8, ProcessInfo.processInfo.activeProcessorCount))
        DispatchQueue.concurrentPerform(iterations: bands) { band in
            EarthRaster.paint(day: day, night: night, sun: sun, pr: pr, scale: scale, pixels: pixels, width: w, height: h,
                              rows: (h * band / bands)..<(h * (band + 1) / bands))
        }
        image = context.makeImage()
        key = wanted
        return image
    }
}
