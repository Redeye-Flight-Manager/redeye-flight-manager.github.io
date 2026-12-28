import Foundation

// The satellite view. The whole world is kept as two pictures, one by day and one by night, each laid out
// flat with longitude across and latitude down. For every dot of the screen this works out which place on
// the earth is there and what the sun is doing there, and takes the colour from the day picture, the night
// picture (city lights), or a blend of the two at dawn and dusk. Plain numbers in, plain bytes out, so it
// can be run and looked at away from a phone.

/// A picture of the whole world as bytes: four per dot (red, green, blue, unused), rows from the north.
final class EarthTexture: @unchecked Sendable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width
        self.height = height
        self.rgba = rgba
    }
}

enum EarthRaster {
    /// Fills some rows of a picture `width` by `height` dots, four bytes a dot with see-through already
    /// multiplied in, top row first. `scale` is how many dots make one point of the screen.
    static func paint(day: EarthTexture, night: EarthTexture?, sun: Vec3, pr: Projector, scale: Double,
                      pixels: UnsafeMutablePointer<UInt8>, width: Int, height: Int, rows: Range<Int>) {
        day.rgba.withUnsafeBufferPointer { dayBytes in
            if let night {
                night.rgba.withUnsafeBufferPointer { nightBytes in
                    fill(dayBytes, day.width, day.height, nightBytes, night.width, night.height, sun, pr, scale, pixels, width, height, rows)
                }
            } else {
                fill(dayBytes, day.width, day.height, nil, 0, 0, sun, pr, scale, pixels, width, height, rows)
            }
        }
    }

    /// One colour from a world picture at a place given in the picture's own dots, smoothed between neighbours.
    @inline(__always)
    private static func sample(_ t: UnsafeBufferPointer<UInt8>, _ w: Int, _ h: Int, _ u: Double, _ v: Double) -> (Double, Double, Double) {
        let fu = u - 0.5, fv = min(max(v - 0.5, 0), Double(h - 1))
        let x0f = fu.rounded(.down), y0f = fv.rounded(.down)
        let ax = fu - x0f, ay = fv - y0f
        var x0 = Int(x0f) % w
        if x0 < 0 { x0 += w }
        let x1 = x0 + 1 == w ? 0 : x0 + 1
        let y0 = Int(y0f), y1 = min(y0 + 1, h - 1)
        let a = (y0 * w + x0) * 4, b = (y0 * w + x1) * 4, c = (y1 * w + x0) * 4, d = (y1 * w + x1) * 4
        let wa = (1 - ax) * (1 - ay), wb = ax * (1 - ay), wc = (1 - ax) * ay, wd = ax * ay
        return (Double(t[a]) * wa + Double(t[b]) * wb + Double(t[c]) * wc + Double(t[d]) * wd,
                Double(t[a + 1]) * wa + Double(t[b + 1]) * wb + Double(t[c + 1]) * wc + Double(t[d + 1]) * wd,
                Double(t[a + 2]) * wa + Double(t[b + 2]) * wb + Double(t[c + 2]) * wc + Double(t[d + 2]) * wd)
    }

    private static func fill(_ day: UnsafeBufferPointer<UInt8>, _ dw: Int, _ dh: Int,
                             _ night: UnsafeBufferPointer<UInt8>?, _ nw: Int, _ nh: Int,
                             _ sun: Vec3, _ pr: Projector, _ scale: Double,
                             _ pixels: UnsafeMutablePointer<UInt8>, _ width: Int, _ height: Int, _ rows: Range<Int>) {
        let dwD = Double(dw), dhD = Double(dh), nwD = Double(nw), nhD = Double(nh)
        let sunPlace = Geo.latLon(sun)
        let sunLat = sunPlace.lat * .pi / 180

        // flat map: what does not change along a row or down a column is worked out once
        var across = [Double](repeating: 0, count: pr.flat ? width : 0)
        var lons = [Double](repeating: 0, count: pr.flat ? width : 0)
        if pr.flat {
            for px in 0..<width {
                let lon = pr.lon0 + ((Double(px) + 0.5) / scale - pr.cx) / pr.k
                lons[px] = lon
                across[px] = cos((lon - sunPlace.lon) * .pi / 180)
            }
        }

        for py in rows.lowerBound..<min(rows.upperBound, height) {
            let y = (Double(py) + 0.5) / scale
            let row = pixels + py * width * 4
            var rowLat = 0.0, rowA = 0.0, rowB = 0.0, rowV = 0.0, rowNV = 0.0
            var rowIn = true
            if pr.flat {
                rowLat = pr.lat0 - (y - pr.cy) / pr.k
                rowIn = abs(rowLat) <= 90
                let phi = rowLat * .pi / 180
                rowA = sin(phi) * sin(sunLat)
                rowB = cos(phi) * cos(sunLat)
                rowV = (0.5 - rowLat / 180) * dhD
                rowNV = (0.5 - rowLat / 180) * nhD
            }
            let vy = (pr.cy - y) / pr.r
            for px in 0..<width {
                let o = px * 4
                var u = 0.0, v = 0.0, nu = 0.0, nv = 0.0, light = 0.0, shade = 1.0, alpha = 1.0
                if pr.flat {
                    if !rowIn {
                        row[o] = 0; row[o + 1] = 0; row[o + 2] = 0; row[o + 3] = 0
                        continue
                    }
                    let turn = lons[px] / 360 + 0.5
                    u = turn * dwD
                    v = rowV
                    nu = turn * nwD
                    nv = rowNV
                    light = rowA + rowB * across[px]
                } else {
                    let ux = ((Double(px) + 0.5) / scale - pr.cx) / pr.r
                    let d = ux * ux + vy * vy
                    if d >= 1 {
                        row[o] = 0; row[o + 1] = 0; row[o + 2] = 0; row[o + 3] = 0
                        continue
                    }
                    let z = (1 - d).squareRoot()
                    let x3 = pr.e.x * ux + pr.n.x * vy + pr.f.x * z
                    let y3 = pr.e.y * ux + pr.n.y * vy + pr.f.y * z
                    let z3 = pr.e.z * ux + pr.n.z * vy + pr.f.z * z
                    let lat = asin(max(-1, min(1, z3)))
                    let turn = atan2(y3, x3) / (2 * .pi) + 0.5
                    let down = 0.5 - lat / .pi
                    u = turn * dwD
                    v = down * dhD
                    nu = turn * nwD
                    nv = down * nhD
                    light = x3 * sun.x + y3 * sun.y + z3 * sun.z
                    shade = 0.60 + 0.40 * z                                   // the globe darkens a little towards its rim
                    alpha = min(1, (1 - d.squareRoot()) * pr.r * scale)        // and its edge is smoothed
                }
                // 0 in full night, 1 in full day, in between through dawn and dusk
                var t = (light + 0.12) / 0.22
                t = t < 0 ? 0 : t > 1 ? 1 : t
                t = t * t * (3 - 2 * t)
                var r = 0.0, g = 0.0, b = 0.0
                if t > 0 {
                    let c = sample(day, dw, dh, u, v)
                    r = c.0 * t; g = c.1 * t; b = c.2 * t
                }
                if t < 1 {
                    if let night {
                        // the night picture is toned down to a deep blue so that only the city lights stand out
                        let c = sample(night, nw, nh, nu, nv)
                        let k = 1 - t
                        r += c.0 * k * 1.25; g += c.1 * k * 0.92; b += c.2 * k * 0.60
                    } else {
                        let c = t > 0 ? (r / t, g / t, b / t) : sample(day, dw, dh, u, v)
                        let k = (1 - t) * 0.16
                        r += c.0 * k; g += c.1 * k; b += c.2 * k * 1.3
                    }
                    let glow = 4 * t * (1 - t)                                // first light: a warm band where night meets day
                    r += 34 * glow; g += 13 * glow
                }
                let m = shade * alpha
                r *= m; g *= m; b *= m
                row[o] = UInt8(r > 255 ? 255 : r)
                row[o + 1] = UInt8(g > 255 ? 255 : g)
                row[o + 2] = UInt8(b > 255 ? 255 : b)
                row[o + 3] = UInt8(alpha * 255)
            }
        }
    }
}
