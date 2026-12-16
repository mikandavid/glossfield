import AppKit

private struct Forecast: Decodable {
    struct Now: Decodable {
        let temperature_2m: Double
        let is_day: Int
        let weather_code: Int
        let time: String
    }
    struct Range: Decodable {
        let temperature_2m_min: [Double]
        let temperature_2m_max: [Double]
    }
    let current: Now
    let daily: Range
}
private struct Location: Decodable {
    let name: String
    let latitude: Double
    let longitude: Double
}
private let place: Location? = {
    guard let data = try? Data(contentsOf: base.appendingPathComponent("weather.json")) else { return nil }
    return try? JSONDecoder().decode(Location.self, from: data)
}()
private let dataFile = base.appendingPathComponent("forecast.json")
private var fetching = false
private var lastAttempt = Date.distantPast
class WeatherGlass: Hover {
    private var reading: Forecast?
    private var asOf = Date.distantPast
    func update() {
        guard let place = place else { return }
        let saved =
            (try? dataFile.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            ?? .distantPast
        if saved != asOf, let data = try? Data(contentsOf: dataFile),
            let parsed = try? JSONDecoder().decode(Forecast.self, from: data)
        {
            reading = parsed
            asOf = saved
            needsDisplay = true
            toolTip =
                "\(place.name) • \(parsed.current.time.replacingOccurrences(of:"T",with:" ")) • Open-Meteo\nClick for Apple Weather"
        }
        guard !fetching, Date().timeIntervalSince(saved) > 3600, Date().timeIntervalSince(lastAttempt) > 900,
            window?.occlusionState.contains(.visible) == true
        else { return }
        fetching = true
        lastAttempt = Date()
        guard
            let forecastURL = URL(
                string:
                    "https://api.open-meteo.com/v1/forecast?latitude=\(place.latitude)&longitude=\(place.longitude)&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1"
            )
        else {
            fetching = false
            return
        }
        let req = URLRequest(
            url: forecastURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            if let data = data, (response as? HTTPURLResponse)?.statusCode == 200, data.count < 32768,
                (try? JSONDecoder().decode(Forecast.self, from: data)) != nil
            {
                try? data.write(to: dataFile, options: .atomic)
            }
            DispatchQueue.main.async {
                fetching = false
                self?.update()
                self?.needsDisplay = true
            }
        }.resume()
    }
    override func mouseUp(with event: NSEvent) {
        if inside != nil { appItem("Weather").open() }
    }
    override func rightMouseDown(with event: NSEvent) {
        let m = NSMenu()
        m.addItem(
            withTitle: "Weather data by Open-Meteo ↗", action: #selector(attribution), keyEquivalent: ""
        ).target = self
        NSMenu.popUpContextMenu(m, with: event, for: self)
    }
    @objc func attribution() { ws.open(URL(string: "https://open-meteo.com/")!) }
    func cloud(_ x: G, _ y: G) {
        let p = NSBezierPath()
        p.move(to: P(x: x - 20, y: y - 10))
        p.curve(
            to: P(x: x - 17, y: y + 11), controlPoint1: P(x: x - 37, y: y - 8),
            controlPoint2: P(x: x - 32, y: y + 12))
        p.curve(
            to: P(x: x + 12, y: y + 15), controlPoint1: P(x: x - 14, y: y + 30),
            controlPoint2: P(x: x + 8, y: y + 32))
        p.curve(
            to: P(x: x + 23, y: y + 7), controlPoint1: P(x: x + 19, y: y + 15),
            controlPoint2: P(x: x + 24, y: y + 12))
        p.curve(
            to: P(x: x + 22, y: y - 10), controlPoint1: P(x: x + 36, y: y + 6),
            controlPoint2: P(x: x + 34, y: y - 10))
        p.close()
        withPaint {
            dropShade(4, -2, 0.5)
            NSGradient(colors: [color(0x728aa6), color(0xdce9fc), .white])?.draw(in: p, angle: 88)
        }
        color(0xf1fbff, 0.84).setStroke()
        p.lineWidth = 0.8
        p.stroke()
    }
    func condition(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51...57: return "Drizzle"
        case 71...77, 85, 86: return "Snow"
        case 95...99: return "Thunderstorms"
        default: return "Rain"
        }
    }
    override func draw(_ dirtyRect: R) {
        let night = reading?.current.is_day == 0
        let r = bounds.insetBy(dx: 8, dy: 9)
        let x = r.minX + 42
        let y = r.midY + 1
        withPaint {
            dropShade(5, -3, 0.6)
            grad(
                r,
                night
                    ? [color(0x5577a2), color(0x21446c), color(0x071935)]
                    : [color(0xcfeeff), color(0x389dea), color(0x07549b)], 9)
        }
        withPaint {
            shape(r, 9).addClip()
            if night {
                for (u, v) in [
                    (12, 19), (31, 39), (65, 36), (53, 26), (18, 4), (73, 16), (122, 32), (143, 19), (163, 7),
                    (89, 35), (151, 40), (77, -6),
                ] {
                    disc(r.minX + G(u), r.midY + G(v), 1, [0x97aff4, 0xffffff])
                }
                radial(x - 7, y + 11, 19, [0xffffff, 0xf6f7ce, 0xc0c7ca])
                disc(x + 2, y + 18, 17, [0x1d3b61, 0x10284d])
            } else {
                for i in 0..<12 {
                    line(
                        point(x - 5, y + 11, 19, G(i * 30)), point(x - 5, y + 11, 24, G(i * 30)),
                        color(0xffed92), 2)
                }
                radial(x - 5, y + 11, 17, [0xfffee4, 0xffef6a, 0xff9700])
            }
            if let code = reading?.current.weather_code, code > 0 {
                cloud(x, y - 5)
                if code >= 51 {
                    for i in -1...1 {
                        let j = x + G(i * 13)
                        if (71...77).contains(code) || (85...86).contains(code) {
                            disc(j, y - 21, 2.2, [0xf4ffff, 0xc3e6fb])
                        } else {
                            line(P(x: j + 3, y: y - 18), P(x: j, y: y - 23), color(0xa7ebff), 2)
                        }
                    }
                }
            }
            let panel = R(x: r.minX, y: r.minY, width: r.width, height: 26)
            fill(panel, color(0x08283e, 0.62))
            fill(R(x: r.minX, y: panel.maxY, width: r.width, height: 0.65), color(0xffffff, 0.65))
            let shine = NSBezierPath(
                ovalIn: R(x: r.minX - 40, y: r.midY + 4, width: r.width + 70, height: 92))
            NSGradient(colors: [color(0xffffff, 0.18), color(0xffffff, 0)])?.draw(in: shine, angle: 90)
        }
        edge(r, color(0x081d36), 9)
        edge(r.insetBy(dx: 1, dy: 1), color(0xf6ffff, 0.84), 8, 0.9)
        withPaint {
            dropShade(2, -1, 0.84)
            label(
                place?.name ?? "Weather", R(x: r.minX + 74, y: r.maxY - 27, width: r.width - 80, height: 25),
                15, .white, true)
            let valid = Date().timeIntervalSince(asOf) < 4 * 3600
            let temp =
                place == nil
                ? "↗" : valid ? (reading.map { "\(Int($0.current.temperature_2m.rounded()))°" } ?? "–") : "–"
            label(
                temp, R(x: r.minX + 74, y: r.minY + 30, width: r.width - 78, height: r.height - 55), 37,
                .white)
            if let report = reading, valid, let hi = report.daily.temperature_2m_max.first,
                let lo = report.daily.temperature_2m_min.first
            {
                let text =
                    condition(report.current.weather_code) + "   " + String(Int(hi.rounded())) + "° / "
                    + String(Int(lo.rounded())) + "°"
                label(text, R(x: r.minX + 4, y: r.minY + 1, width: r.width - 8, height: 25), 12)
            } else {
                label(
                    place == nil ? "Open Weather" : "Weather data by Open-Meteo",
                    R(x: r.minX, y: r.minY, width: r.width, height: 26), 12)
            }
        }
    }
}
