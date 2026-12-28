import Foundation

/// A closed outline of land, or a stretch of border, as points on the globe.
struct Trace {
    let points: [Vec3]
    /// The same points as longitude (x) and latitude (y) in degrees, for the flat map.
    let flat: [Pt]
    let centre: Vec3
    /// The angle from the centre to its farthest point, in radians.
    let reach: Double
    /// Its westernmost and easternmost longitudes.
    let west: Double
    let east: Double
}

/// The shapes of the world's land, from Natural Earth (public domain), in two levels of detail.
final class MapData {
    struct Shapes {
        var land: [Trace] = []
        var borders: [Trace] = []
    }

    let coarse: Shapes
    let fine: Shapes

    /// Made from the two shape files that ship inside the app.
    init(coarse: Data, fine: Data) {
        self.coarse = MapData.read(coarse)
        self.fine = MapData.read(fine)
    }

    /// The file is: the letters FCM1, a count of land outlines, each a count of points and then the points as
    /// pairs of whole numbers (hundredths of a degree, longitude first), then the same again for borders.
    private static func read(_ data: Data) -> Shapes {
        guard data.count > 8 else { return Shapes() }
        let bytes = [UInt8](data)
        var at = 4
        func count() -> Int {
            guard at + 4 <= bytes.count else { return 0 }
            let v = Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
            at += 4
            return v
        }
        func number() -> Double {
            let v = Int16(bitPattern: UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8)
            at += 2
            return Double(v) / 100
        }
        func group() -> [Trace] {
            var out: [Trace] = []
            for _ in 0..<count() {
                let n = count()
                guard n > 0, at + n * 4 <= bytes.count else { break }
                var points: [Vec3] = []
                var flat: [Pt] = []
                points.reserveCapacity(n)
                flat.reserveCapacity(n)
                var sum = Vec3(x: 0, y: 0, z: 0)
                var west = 180.0, east = -180.0
                var shift = 0.0, lastLon = 0.0, lastLat = 0.0
                for i in 0..<n {
                    let lon = number(), lat = number()
                    let p = Geo.unit(lat: lat, lon: lon)
                    points.append(p)
                    // an island that sits across the date line is kept in one piece on the flat map by letting
                    // its longitudes run past 180; the run along the south pole that closes Antarctica is left alone
                    if i > 0 && abs(lon - lastLon) > 180 && abs(lat) < 89.5 && abs(lastLat) < 89.5 {
                        shift += lon < lastLon ? 360 : -360
                    }
                    lastLon = lon
                    lastLat = lat
                    flat.append(Pt(x: lon + shift, y: lat))
                    west = min(west, lon + shift)
                    east = max(east, lon + shift)
                    sum = sum + p
                }
                let centre = sum.unit
                var least = 1.0
                for p in points { least = min(least, centre.dot(p)) }
                out.append(Trace(points: points, flat: flat, centre: centre, reach: acos(max(-1, min(1, least))), west: west, east: east))
            }
            return out
        }
        var shapes = Shapes()
        shapes.land = group()
        shapes.borders = group()
        return shapes
    }
}
