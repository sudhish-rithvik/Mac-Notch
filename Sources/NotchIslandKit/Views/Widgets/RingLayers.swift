import SwiftUI

/// A dial's arc as Core Animation layers: the track and the fill are one arc each (`strokeEnd` is how far it is filled), the
/// bead at the fill's end a layer of its own — and a new value glides there on the render server, its colour too, nothing
/// done on the main thread between readings. As SwiftUI's animation the fill's glide was 600 ms of the main thread in 0.8 s
/// for one change.
struct RingLayers: NSViewRepresentable {
    let fraction: Double
    let diameter: CGFloat
    let line: CGFloat
    let track: Color
    let fill: Color
    /// The least that is filled.
    let minimumFill: Double

    func makeNSView(context: Context) -> RingLayerView { RingLayerView() }

    func updateNSView(_ view: RingLayerView, context: Context) {
        let filled = min(max(fraction, 0), 1)
        view.show(RingLayerView.Ring(diameter: diameter, line: line, track: NSColor(track).cgColor, fill: NSColor(fill).cgColor,
                                     filled: max(filled, minimumFill), beadAt: filled))
    }
}

final class RingLayerView: NSView {
    struct Ring: Equatable {
        var diameter: CGFloat
        var line: CGFloat
        var track: CGColor
        var fill: CGColor
        var filled: Double
        var beadAt: Double

        /// Open at the bottom, from 135° (bottom left) round through the top to 405°.
        private static let start = 135.0, sweep = 270.0

        private var center: CGPoint { CGPoint(x: diameter / 2, y: diameter / 2) }
        /// Of the stroke's middle line.
        private var radius: CGFloat { (diameter - line) / 2 }

        private func angle(_ fraction: Double) -> CGFloat { (Self.start + Self.sweep * fraction) * .pi / 180 }

        func point(at fraction: Double) -> CGPoint {
            CGPoint(x: center.x + cos(angle(fraction)) * radius, y: center.y + sin(angle(fraction)) * radius)
        }

        /// The arc from `from` to `to` of the sweep (either way round).
        func arc(from: Double, to: Double) -> CGPath {
            let path = CGMutablePath()
            path.addArc(center: center, radius: radius, startAngle: angle(from), endAngle: angle(to), clockwise: to < from)
            return path
        }
    }

    /// How long a new value takes to glide there.
    private static let duration = 0.6

    private let track = CAShapeLayer()
    private let fill = CAShapeLayer()
    private let bead = CAShapeLayer()
    private var ring: Ring?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        for shape in [track, fill] {
            shape.fillColor = nil
            shape.strokeStart = 0
            shape.lineCap = .round
        }
        bead.strokeColor = CGColor(gray: 0, alpha: 0.85)
        for sublayer in [track, fill, bead] { layer?.addSublayer(sublayer) }
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ new: Ring) {
        guard new != ring else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let old = ring
        ring = new
        let glides = old?.diameter == new.diameter && old?.line == new.line
        if !glides {
            let whole = new.arc(from: 0, to: 1)
            for shape in [track, fill] {
                shape.frame = bounds
                shape.path = whole
                shape.lineWidth = new.line
            }
        }
        track.strokeColor = new.track

        // The fill: from where it is now (a glide under way too) to the new value.
        let was = Double(fill.presentation()?.strokeEnd ?? fill.strokeEnd)
        if glides, old?.filled != new.filled {
            let glide = CABasicAnimation(keyPath: "strokeEnd")
            glide.fromValue = was
            glide.toValue = new.filled
            glide.duration = Self.duration
            glide.timingFunction = CAMediaTimingFunction(name: .easeOut)
            fill.add(glide, forKey: "glide")
        }
        fill.strokeEnd = new.filled
        fill.strokeColor = new.fill
        // Nothing filled: no stroke at all (a round end would leave a dot).
        fill.isHidden = new.filled <= 0

        // The bead at the fill's end, gliding along the arc with it.
        guard new.beadAt > 0.005 else {
            bead.isHidden = true
            return
        }
        let side = new.line * 1.43
        bead.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        bead.path = CGPath(ellipseIn: bead.bounds, transform: nil)
        bead.lineWidth = new.line * 0.29
        bead.fillColor = new.fill
        bead.position = new.point(at: new.beadAt)
        if glides, !bead.isHidden, old?.beadAt != new.beadAt {
            let glide = CAKeyframeAnimation(keyPath: "position")
            glide.path = new.arc(from: was, to: new.beadAt)
            glide.calculationMode = .paced
            glide.duration = Self.duration
            glide.timingFunction = CAMediaTimingFunction(name: .easeOut)
            bead.add(glide, forKey: "glide")
        }
        bead.isHidden = false
    }
}
