import SwiftUI

/// Plays the app's own explainer animations (Lottie JSON, `Resources/Animations`).
/// A small renderer for what those files use: shape layers with groups, rectangles, ellipses, paths,
/// solid and linear-gradient fills and strokes, dashes, trim paths and animated transforms.
/// No library and no network. With Reduce Motion it shows one still frame.
struct LottieView: View {
    let name: String
    /// Off: plays once from the start and stays on the last frame.
    var loops = true
    @State private var startedAt: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let animation = LottieAnimation.named(name) {
            // Read here, not in the closure below: a state read only there is not followed and stays empty.
            let start = startedAt
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let frame = frame(of: animation, at: timeline.date, start: start)
                Canvas { context, size in
                    animation.draw(frame: frame, in: &context, size: size)
                }
            }
            .aspectRatio(animation.size.width / animation.size.height, contentMode: .fit)
            .accessibilityHidden(true)
            .task {
                await Self.waitForFirstFrame()
                startedAt = .now
            }
        }
    }

    /// Right after launch the first frame comes late, and the start of a one-time animation would be lost.
    static func waitForFirstFrame() async {
        for _ in 0..<2 { try? await Task.sleep(for: .milliseconds(40)) }
    }

    private func frame(of animation: LottieAnimation, at date: Date, start: Date?) -> Double {
        if reduceMotion { return animation.stillFrame }
        if loops { return animation.frame(at: date.timeIntervalSinceReferenceDate) }
        return animation.frameOnce(at: start.map { date.timeIntervalSince($0) } ?? 0)
    }
}

// MARK: - Model

/// A parsed animation. Parsed once per name and kept for the app's lifetime (12 small files).
final class LottieAnimation {
    let size: CGSize
    let frameRate: Double
    let inPoint: Double
    let outPoint: Double
    fileprivate let layers: [LottieLayer]

    private static var cache: [String: LottieAnimation] = [:]

    static func named(_ name: String) -> LottieAnimation? {
        if let cached = cache[name] { return cached }
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let animation = LottieAnimation(data: data) else { return nil }
        cache[name] = animation
        return animation
    }

    init?(data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let width = root["w"] as? Double, let height = root["h"] as? Double else { return nil }
        size = CGSize(width: width, height: height)
        frameRate = root["fr"] as? Double ?? 30
        inPoint = root["ip"] as? Double ?? 0
        outPoint = root["op"] as? Double ?? 60
        layers = (root["layers"] as? [[String: Any]] ?? []).compactMap(LottieLayer.init)
    }

    /// Loops from the first frame.
    func frame(at seconds: TimeInterval) -> Double {
        let length = max(outPoint - inPoint, 1)
        return inPoint + (seconds * frameRate).truncatingRemainder(dividingBy: length)
    }

    func frameOnce(at seconds: TimeInterval) -> Double {
        min(inPoint + max(seconds, 0) * frameRate, outPoint - 1)
    }

    /// Three quarters in, where these explainers show their result.
    var stillFrame: Double { inPoint + (outPoint - inPoint) * 0.75 }

    func draw(frame: Double, in context: inout GraphicsContext, size target: CGSize) {
        let scale = min(target.width / size.width, target.height / size.height)
        context.translateBy(x: (target.width - size.width * scale) / 2, y: (target.height - size.height * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        // The first layer is on top.
        for layer in layers.reversed() where frame >= layer.inPoint && frame < layer.outPoint {
            var layerContext = context
            layer.transform.apply(at: frame, to: &layerContext)
            LottieShape.draw(layer.shapes, at: frame, in: &layerContext)
        }
    }
}

private struct LottieLayer {
    let inPoint: Double
    let outPoint: Double
    let transform: LottieTransform
    let shapes: [LottieShape]

    init?(_ json: [String: Any]) {
        guard json["ty"] as? Int == 4 else { return nil }
        inPoint = json["ip"] as? Double ?? 0
        outPoint = json["op"] as? Double ?? .infinity
        transform = LottieTransform(json["ks"] as? [String: Any] ?? [:])
        shapes = LottieShape.parse(json["shapes"])
    }
}

/// Anchor, position, scale (percent), rotation (degrees), opacity (percent).
private struct LottieTransform {
    let anchor: LottieValue
    let position: LottieValue
    let scale: LottieValue
    let rotation: LottieValue
    let opacity: LottieValue

    init(_ json: [String: Any]) {
        anchor = LottieValue(json["a"], default: [0, 0])
        position = LottieValue(json["p"], default: [0, 0])
        scale = LottieValue(json["s"], default: [100, 100])
        rotation = LottieValue(json["r"], default: [0])
        opacity = LottieValue(json["o"], default: [100])
    }

    func apply(at frame: Double, to context: inout GraphicsContext) {
        let p = position.point(at: frame), a = anchor.point(at: frame)
        let s = scale.values(at: frame)
        context.translateBy(x: p.x, y: p.y)
        context.rotate(by: .degrees(rotation.scalar(at: frame)))
        context.scaleBy(x: s[0] / 100, y: (s.count > 1 ? s[1] : s[0]) / 100)
        context.translateBy(x: -a.x, y: -a.y)
        context.opacity *= opacity.scalar(at: frame) / 100
    }
}

// MARK: - Shapes

private indirect enum LottieShape {
    case group([LottieShape])
    case transform(LottieTransform)
    case rect(position: LottieValue, size: LottieValue, radius: LottieValue)
    case ellipse(position: LottieValue, size: LottieValue)
    case path(Path)
    case fill(color: LottieValue, opacity: LottieValue)
    case gradientFill(LottieGradient)
    case stroke(color: LottieValue, opacity: LottieValue, width: LottieValue, style: StrokeStyle, dash: [LottieValue])
    case gradientStroke(LottieGradient, width: LottieValue, style: StrokeStyle)
    case trim(start: LottieValue, end: LottieValue, offset: LottieValue)

    static func parse(_ json: Any?) -> [LottieShape] {
        (json as? [[String: Any]] ?? []).compactMap { item in
            if item["hd"] as? Bool == true { return nil }
            switch item["ty"] as? String {
            case "gr": return .group(parse(item["it"]))
            case "tr": return .transform(LottieTransform(item))
            case "rc":
                return .rect(position: LottieValue(item["p"], default: [0, 0]), size: LottieValue(item["s"], default: [0, 0]),
                             radius: LottieValue(item["r"], default: [0]))
            case "el": return .ellipse(position: LottieValue(item["p"], default: [0, 0]), size: LottieValue(item["s"], default: [0, 0]))
            case "sh": return LottieShape.bezier(item["ks"]).map(LottieShape.path)
            case "fl": return .fill(color: LottieValue(item["c"], default: [0, 0, 0, 1]), opacity: LottieValue(item["o"], default: [100]))
            case "gf": return LottieGradient(item).map(LottieShape.gradientFill)
            case "st":
                let dash = (item["d"] as? [[String: Any]] ?? []).filter { $0["n"] as? String != "o" }
                    .map { LottieValue($0["v"], default: [0]) }
                return .stroke(color: LottieValue(item["c"], default: [0, 0, 0, 1]), opacity: LottieValue(item["o"], default: [100]),
                               width: LottieValue(item["w"], default: [1]), style: strokeStyle(item), dash: dash)
            case "gs":
                return LottieGradient(item).map { .gradientStroke($0, width: LottieValue(item["w"], default: [1]), style: strokeStyle(item)) }
            case "tm":
                return .trim(start: LottieValue(item["s"], default: [0]), end: LottieValue(item["e"], default: [100]),
                             offset: LottieValue(item["o"], default: [0]))
            default: return nil
            }
        }
    }

    private static func strokeStyle(_ item: [String: Any]) -> StrokeStyle {
        let cap: CGLineCap = switch item["lc"] as? Int { case 2: .round; case 3: .square; default: .butt }
        let join: CGLineJoin = switch item["lj"] as? Int { case 2: .round; case 3: .bevel; default: .miter }
        return StrokeStyle(lineCap: cap, lineJoin: join, miterLimit: item["ml"] as? Double ?? 4)
    }

    /// A static bezier (`v` points, `i`/`o` tangents relative to each point, `c` closed).
    private static func bezier(_ json: Any?) -> Path? {
        guard let property = json as? [String: Any], let shape = property["k"] as? [String: Any],
              let points = shape["v"] as? [[Double]], !points.isEmpty else { return nil }
        let ins = shape["i"] as? [[Double]] ?? [], outs = shape["o"] as? [[Double]] ?? []
        func point(_ list: [[Double]], _ index: Int) -> CGPoint {
            index < list.count && list[index].count > 1 ? CGPoint(x: list[index][0], y: list[index][1]) : .zero
        }
        let vertex = { (index: Int) in point(points, index) }
        var path = Path()
        path.move(to: vertex(0))
        let closed = shape["c"] as? Bool ?? false
        let count = points.count
        for index in 1..<(closed ? count + 1 : count) {
            let current = index % count, previous = index - 1
            let control1 = vertex(previous) + point(outs, previous), control2 = vertex(current) + point(ins, current)
            path.addCurve(to: vertex(current), control1: control1, control2: control2)
        }
        if closed { path.closeSubpath() }
        return path
    }

    /// Lottie paints top-down: in a group, a fill or stroke paints the paths listed before it, and
    /// items listed first are drawn on top. So the group is drawn from its last item to its first.
    static func draw(_ items: [LottieShape], at frame: Double, in context: inout GraphicsContext) {
        var local = context
        for case .transform(let transform) in items { transform.apply(at: frame, to: &local) }
        var paths = Path()
        var trim: (Double, Double, Double)?
        for case .trim(let start, let end, let offset) in items {
            trim = (start.scalar(at: frame), end.scalar(at: frame), offset.scalar(at: frame))
        }
        for item in items {
            switch item {
            case .rect(let position, let size, let radius):
                let p = position.point(at: frame), s = size.point(at: frame)
                let rect = CGRect(x: p.x - s.x / 2, y: p.y - s.y / 2, width: s.x, height: s.y)
                let r = min(radius.scalar(at: frame), min(s.x, s.y) / 2)
                paths.addPath(Path(roundedRect: rect, cornerRadius: max(r, 0), style: .circular))
            case .ellipse(let position, let size):
                let p = position.point(at: frame), s = size.point(at: frame)
                paths.addEllipse(in: CGRect(x: p.x - s.x / 2, y: p.y - s.y / 2, width: s.x, height: s.y))
            case .path(let path):
                paths.addPath(path)
            default:
                break
            }
        }
        if let (start, end, offset) = trim {
            let shift = offset / 360
            var from = start / 100 + shift, to = end / 100 + shift
            if from > to { swap(&from, &to) }
            from -= floor(from)
            to = from + min(max(end - start, start - end) / 100, 1)
            if to <= 1 {
                paths = paths.trimmedPath(from: from, to: to)
            } else {
                var wrapped = paths.trimmedPath(from: from, to: 1)
                wrapped.addPath(paths.trimmedPath(from: 0, to: to - 1))
                paths = wrapped
            }
        }
        for item in items.reversed() {
            switch item {
            case .group(let children):
                draw(children, at: frame, in: &local)
            case .fill(let color, let opacity):
                local.fill(paths, with: .color(color.color(at: frame, opacity: opacity.scalar(at: frame))))
            case .gradientFill(let gradient):
                local.fill(paths, with: gradient.shading(at: frame))
            case .stroke(let color, let opacity, let width, var style, let dash):
                style.lineWidth = width.scalar(at: frame)
                style.dash = dash.map { CGFloat($0.scalar(at: frame)) }
                local.stroke(paths, with: .color(color.color(at: frame, opacity: opacity.scalar(at: frame))), style: style)
            case .gradientStroke(let gradient, let width, var style):
                style.lineWidth = width.scalar(at: frame)
                local.stroke(paths, with: gradient.shading(at: frame), style: style)
            default:
                break
            }
        }
    }
}

/// Linear gradients only (`t` 1), which is all these files use; radial ones are drawn linear.
private struct LottieGradient {
    let start: LottieValue
    let end: LottieValue
    let opacity: LottieValue
    let stops: LottieValue
    let colorCount: Int

    init?(_ item: [String: Any]) {
        guard let gradient = item["g"] as? [String: Any], let count = gradient["p"] as? Int else { return nil }
        start = LottieValue(item["s"], default: [0, 0])
        end = LottieValue(item["e"], default: [0, 0])
        opacity = LottieValue(item["o"], default: [100])
        stops = LottieValue(gradient["k"], default: [])
        colorCount = count
    }

    func shading(at frame: Double) -> GraphicsContext.Shading {
        let values = stops.values(at: frame)
        let alpha = opacity.scalar(at: frame) / 100
        var list: [Gradient.Stop] = []
        for index in 0..<colorCount where index * 4 + 3 < values.count {
            let base = index * 4
            list.append(.init(
                color: Color(red: values[base + 1], green: values[base + 2], blue: values[base + 3], opacity: alpha),
                location: values[base]
            ))
        }
        return .linearGradient(Gradient(stops: list), startPoint: start.point(at: frame), endPoint: end.point(at: frame))
    }
}

// MARK: - Animated values

/// A property: fixed, or keyframes eased with cubic beziers (`o` out of a key, `i` into the next).
private struct LottieValue {
    private struct Key {
        let time: Double
        let values: [Double]
        let hold: Bool
        let easeOut: [CGPoint]
        let easeIn: [CGPoint]
    }

    private let fixed: [Double]
    private let keys: [Key]

    init(_ json: Any?, default fallback: [Double]) {
        guard let property = json as? [String: Any] else {
            fixed = fallback
            keys = []
            return
        }
        if property["a"] as? Int == 1, let list = property["k"] as? [[String: Any]] {
            keys = list.map { key in
                Key(
                    time: key["t"] as? Double ?? 0,
                    values: Self.numbers(key["s"]) ?? [],
                    hold: key["h"] as? Int == 1,
                    easeOut: Self.ease(key["o"]),
                    easeIn: Self.ease(key["i"])
                )
            }
            fixed = keys.first?.values ?? fallback
        } else {
            fixed = Self.numbers(property["k"]) ?? fallback
            keys = []
        }
    }

    private static func numbers(_ json: Any?) -> [Double]? {
        if let number = json as? Double { return [number] }
        return json as? [Double]
    }

    /// One control point per dimension.
    private static func ease(_ json: Any?) -> [CGPoint] {
        guard let point = json as? [String: Any] else { return [] }
        let xs = numbers(point["x"]) ?? [], ys = numbers(point["y"]) ?? []
        return zip(xs, ys).map { CGPoint(x: $0, y: $1) }
    }

    func values(at frame: Double) -> [Double] {
        guard let first = keys.first else { return fixed }
        if frame <= first.time { return first.values }
        for index in 0..<(keys.count - 1) {
            let key = keys[index], next = keys[index + 1]
            guard frame < next.time else { continue }
            if key.hold || next.values.isEmpty { return key.values }
            let progress = (frame - key.time) / max(next.time - key.time, 0.0001)
            return key.values.indices.map { dimension in
                let out = key.easeOut.isEmpty ? CGPoint(x: 0, y: 0) : key.easeOut[min(dimension, key.easeOut.count - 1)]
                let into = key.easeIn.isEmpty ? CGPoint(x: 1, y: 1) : key.easeIn[min(dimension, key.easeIn.count - 1)]
                let eased = Self.cubic(progress, out, into)
                let to = dimension < next.values.count ? next.values[dimension] : key.values[dimension]
                return key.values[dimension] + (to - key.values[dimension]) * eased
            }
        }
        return keys.last(where: { !$0.values.isEmpty })?.values ?? fixed
    }

    func scalar(at frame: Double) -> Double { values(at: frame).first ?? 0 }

    func point(at frame: Double) -> CGPoint {
        let v = values(at: frame)
        return CGPoint(x: v.first ?? 0, y: v.count > 1 ? v[1] : 0)
    }

    /// Lottie colors are 0…1 RGBA.
    func color(at frame: Double, opacity percent: Double) -> Color {
        let v = values(at: frame)
        guard v.count >= 3 else { return .clear }
        return Color(red: v[0], green: v[1], blue: v[2], opacity: (v.count > 3 ? v[3] : 1) * percent / 100)
    }

    /// Cubic bezier easing from (0,0) to (1,1): finds t for x, returns y.
    private static func cubic(_ x: Double, _ p1: CGPoint, _ p2: CGPoint) -> Double {
        func bezier(_ t: Double, _ a: Double, _ b: Double) -> Double {
            3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t
        }
        var low = 0.0, high = 1.0, t = x
        for _ in 0..<20 {
            let value = bezier(t, p1.x, p2.x)
            if abs(value - x) < 0.0005 { break }
            if value < x { low = t } else { high = t }
            t = (low + high) / 2
        }
        return bezier(t, p1.y, p2.y)
    }
}

private func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
