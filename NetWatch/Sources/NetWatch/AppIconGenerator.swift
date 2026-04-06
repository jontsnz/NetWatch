import AppKit
import CoreGraphics

/// Generates the NetWatch app icon programmatically using Core Graphics.
/// This ensures the icon displays correctly in the Dock even when running
/// the bare binary outside of a .app bundle.
enum AppIconGenerator {

    /// Creates the NetWatch app icon as an NSImage at the given size.
    static func makeIcon(size: CGFloat = 1024) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()

        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }

        let s = size  // shorthand

        // ── Background rounded rect ──────────────────────────────────────
        let cornerRadius = s * 0.223  // macOS icon corner ratio
        let bgPath = CGPath(
            roundedRect: CGRect(x: 0, y: 0, width: s, height: s),
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )

        // Dark gradient background
        ctx.saveGState()
        ctx.addPath(bgPath)
        ctx.clip()
        let bgColors = [
            CGColor(red: 0.102, green: 0.102, blue: 0.180, alpha: 1.0),  // #1a1a2e
            CGColor(red: 0.086, green: 0.129, blue: 0.243, alpha: 1.0),  // #16213e
        ]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: bgColors as CFArray,
                                     locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(gradient,
                                  start: CGPoint(x: 0, y: s),
                                  end: CGPoint(x: s, y: 0),
                                  options: [])
        }
        ctx.restoreGState()

        // ── Helper: flip Y (CG origin is bottom-left, SVG is top-left) ──
        func fy(_ y: CGFloat) -> CGFloat { s - y }

        // ── Globe circle ─────────────────────────────────────────────────
        let cx = s * 0.5
        let cy = fy(s * 0.449)  // 460/1024
        let gr = s * 0.234      // 240/1024

        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.0, green: 0.824, blue: 1.0, alpha: 0.18))
        ctx.setLineWidth(s * 0.003)
        ctx.strokeEllipse(in: CGRect(x: cx - gr, y: cy - gr, width: gr * 2, height: gr * 2))
        ctx.restoreGState()

        // Globe horizontal ellipses
        for ry in [0.078, 0.156] {  // 80/1024, 160/1024
            let ery = s * CGFloat(ry)
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(red: 0.227, green: 0.482, blue: 0.835, alpha: 0.25))
            ctx.setLineWidth(s * 0.002)
            ctx.strokeEllipse(in: CGRect(x: cx - gr, y: cy - ery, width: gr * 2, height: ery * 2))
            ctx.restoreGState()
        }

        // Globe vertical ellipse
        let vrx = s * 0.098  // 100/1024
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.227, green: 0.482, blue: 0.835, alpha: 0.25))
        ctx.setLineWidth(s * 0.002)
        ctx.strokeEllipse(in: CGRect(x: cx - vrx, y: cy - gr, width: vrx * 2, height: gr * 2))
        ctx.restoreGState()

        // Globe cross lines
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.227, green: 0.482, blue: 0.835, alpha: 0.25))
        ctx.setLineWidth(s * 0.002)
        // Vertical
        ctx.move(to: CGPoint(x: cx, y: cy - gr))
        ctx.addLine(to: CGPoint(x: cx, y: cy + gr))
        ctx.strokePath()
        // Horizontal
        ctx.move(to: CGPoint(x: cx - gr, y: cy))
        ctx.addLine(to: CGPoint(x: cx + gr, y: cy))
        ctx.strokePath()
        ctx.restoreGState()

        // ── Network nodes ────────────────────────────────────────────────
        let cyanColor = CGColor(red: 0.0, green: 0.824, blue: 1.0, alpha: 1.0)
        let blueColor = CGColor(red: 0.227, green: 0.482, blue: 0.835, alpha: 1.0)

        struct Node { let x: CGFloat; let y: CGFloat; let r: CGFloat; let color: CGColor; let alpha: CGFloat }
        let nodes: [Node] = [
            Node(x: 0.500, y: 0.332, r: 0.016, color: cyanColor, alpha: 0.9),
            Node(x: 0.371, y: 0.508, r: 0.012, color: cyanColor, alpha: 0.7),
            Node(x: 0.629, y: 0.508, r: 0.012, color: cyanColor, alpha: 0.7),
            Node(x: 0.430, y: 0.391, r: 0.010, color: blueColor, alpha: 0.6),
            Node(x: 0.586, y: 0.410, r: 0.010, color: blueColor, alpha: 0.6),
            Node(x: 0.500, y: 0.566, r: 0.014, color: cyanColor, alpha: 0.8),
        ]

        for node in nodes {
            let nr = s * node.r
            let nx = s * node.x
            let ny = fy(s * node.y)
            ctx.saveGState()
            ctx.setFillColor(node.color.copy(alpha: node.alpha)!)
            ctx.fillEllipse(in: CGRect(x: nx - nr, y: ny - nr, width: nr * 2, height: nr * 2))
            ctx.restoreGState()
        }

        // ── Connection lines between nodes ───────────────────────────────
        let connections: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.500, 0.332, 0.430, 0.391),
            (0.500, 0.332, 0.586, 0.410),
            (0.430, 0.391, 0.371, 0.508),
            (0.586, 0.410, 0.629, 0.508),
            (0.371, 0.508, 0.500, 0.566),
            (0.629, 0.508, 0.500, 0.566),
        ]

        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.0, green: 0.824, blue: 1.0, alpha: 0.4))
        ctx.setLineWidth(s * 0.002)
        for (x1, y1, x2, y2) in connections {
            ctx.move(to: CGPoint(x: s * x1, y: fy(s * y1)))
            ctx.addLine(to: CGPoint(x: s * x2, y: fy(s * y2)))
            ctx.strokePath()
        }
        ctx.restoreGState()

        // ── Download sparkline (cyan) ────────────────────────────────────
        let dlPoints: [(CGFloat, CGFloat)] = [
            (0.176, 0.742), (0.225, 0.723), (0.273, 0.732), (0.322, 0.703),
            (0.371, 0.684), (0.420, 0.713), (0.469, 0.664), (0.518, 0.645),
            (0.566, 0.674), (0.615, 0.635), (0.664, 0.625), (0.713, 0.654),
            (0.762, 0.615), (0.811, 0.605),
        ]

        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.0, green: 0.824, blue: 1.0, alpha: 0.9))
        ctx.setLineWidth(s * 0.005)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for (i, pt) in dlPoints.enumerated() {
            let p = CGPoint(x: s * pt.0, y: fy(s * pt.1))
            if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
        }
        ctx.strokePath()
        ctx.restoreGState()

        // ── Upload sparkline (pink) ──────────────────────────────────────
        let ulPoints: [(CGFloat, CGFloat)] = [
            (0.176, 0.791), (0.225, 0.781), (0.273, 0.771), (0.322, 0.786),
            (0.371, 0.766), (0.420, 0.776), (0.469, 0.752), (0.518, 0.762),
            (0.566, 0.742), (0.615, 0.757), (0.664, 0.737), (0.713, 0.747),
            (0.762, 0.727), (0.811, 0.732),
        ]

        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.973, green: 0.341, blue: 0.651, alpha: 0.8))
        ctx.setLineWidth(s * 0.004)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for (i, pt) in ulPoints.enumerated() {
            let p = CGPoint(x: s * pt.0, y: fy(s * pt.1))
            if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
        }
        ctx.strokePath()
        ctx.restoreGState()

        // ── Down arrow indicator ─────────────────────────────────────────
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.0, green: 0.824, blue: 1.0, alpha: 0.8))
        let dax = s * 0.146; let day = fy(s * 0.720)
        let das = s * 0.015
        ctx.move(to: CGPoint(x: dax, y: day - das * 1.3))
        ctx.addLine(to: CGPoint(x: dax + das, y: day))
        ctx.addLine(to: CGPoint(x: dax + das * 0.5, y: day))
        ctx.addLine(to: CGPoint(x: dax + das * 0.5, y: day + das * 1.3))
        ctx.addLine(to: CGPoint(x: dax - das * 0.5, y: day + das * 1.3))
        ctx.addLine(to: CGPoint(x: dax - das * 0.5, y: day))
        ctx.addLine(to: CGPoint(x: dax - das, y: day))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()

        // ── Up arrow indicator ───────────────────────────────────────────
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.973, green: 0.341, blue: 0.651, alpha: 0.8))
        let uax = s * 0.146; let uay = fy(s * 0.810)
        let uas = s * 0.015
        ctx.move(to: CGPoint(x: uax, y: uay + uas * 1.3))
        ctx.addLine(to: CGPoint(x: uax + uas, y: uay))
        ctx.addLine(to: CGPoint(x: uax + uas * 0.5, y: uay))
        ctx.addLine(to: CGPoint(x: uax + uas * 0.5, y: uay - uas * 1.3))
        ctx.addLine(to: CGPoint(x: uax - uas * 0.5, y: uay - uas * 1.3))
        ctx.addLine(to: CGPoint(x: uax - uas * 0.5, y: uay))
        ctx.addLine(to: CGPoint(x: uax - uas, y: uay))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()

        image.unlockFocus()
        return image
    }
}
