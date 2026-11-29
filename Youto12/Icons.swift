import UIKit

/// Tab-Icons als Vektorzeichnungen (iOS 12 hat keine SF Symbols).
enum Icons {
    private static func make(_ draw: () -> Void) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 26, height: 26))
        let img = r.image { _ in
            UIColor.black.setStroke()
            UIColor.black.setFill()
            draw()
        }
        return img.withRenderingMode(.alwaysTemplate)
    }

    private static func stroke(_ p: UIBezierPath, _ width: CGFloat) {
        p.lineWidth = width
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        p.stroke()
    }

    static let home: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 3, y: 13))
        p.addLine(to: CGPoint(x: 13, y: 4))
        p.addLine(to: CGPoint(x: 23, y: 13))
        p.move(to: CGPoint(x: 6, y: 11))
        p.addLine(to: CGPoint(x: 6, y: 23))
        p.addLine(to: CGPoint(x: 11, y: 23))
        p.addLine(to: CGPoint(x: 11, y: 16))
        p.addLine(to: CGPoint(x: 15, y: 16))
        p.addLine(to: CGPoint(x: 15, y: 23))
        p.addLine(to: CGPoint(x: 20, y: 23))
        p.addLine(to: CGPoint(x: 20, y: 11))
        stroke(p, 2)
    }

    /// App logo (colored): red circle with a play triangle.
    static let logo: UIImage = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
        return r.image { _ in
            Theme.accent.setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 24, height: 24)).fill()
            UIColor.white.setFill()
            let t = UIBezierPath()
            t.move(to: CGPoint(x: 9.5, y: 7))
            t.addLine(to: CGPoint(x: 9.5, y: 17))
            t.addLine(to: CGPoint(x: 17.5, y: 12))
            t.close()
            t.fill()
        }
    }()

    /// Shorts symbol in color (for the shorts row in the feed).
    static let shortsColored: UIImage = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22))
        return r.image { _ in
            Theme.accent.setFill()
            UIBezierPath(roundedRect: CGRect(x: 5, y: 1, width: 12, height: 20), cornerRadius: 4).fill()
            UIColor.white.setFill()
            let t = UIBezierPath()
            t.move(to: CGPoint(x: 9, y: 7.5))
            t.addLine(to: CGPoint(x: 9, y: 14.5))
            t.addLine(to: CGPoint(x: 14, y: 11))
            t.close()
            t.fill()
        }
    }()

    static let shorts: UIImage = make {
        stroke(UIBezierPath(roundedRect: CGRect(x: 7, y: 2.5, width: 12, height: 21), cornerRadius: 3.5), 2)
        let tri = UIBezierPath()
        tri.move(to: CGPoint(x: 11, y: 9))
        tri.addLine(to: CGPoint(x: 11, y: 17))
        tri.addLine(to: CGPoint(x: 16.5, y: 13))
        tri.close()
        tri.fill()
    }

    static let search: UIImage = make {
        stroke(UIBezierPath(ovalIn: CGRect(x: 4, y: 4, width: 14, height: 14)), 2.2)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 16, y: 16))
        p.addLine(to: CGPoint(x: 23, y: 23))
        stroke(p, 2.6)
    }

    static let subscriptions: UIImage = make {
        stroke(UIBezierPath(roundedRect: CGRect(x: 3, y: 8, width: 20, height: 15), cornerRadius: 3), 2)
        let line = UIBezierPath()
        line.move(to: CGPoint(x: 6, y: 4.5))
        line.addLine(to: CGPoint(x: 20, y: 4.5))
        stroke(line, 2)
        let tri = UIBezierPath()
        tri.move(to: CGPoint(x: 11, y: 12))
        tri.addLine(to: CGPoint(x: 11, y: 19))
        tri.addLine(to: CGPoint(x: 17, y: 15.5))
        tri.close()
        tri.fill()
    }

    static let library: UIImage = make {
        stroke(UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 20, height: 20)), 2)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 13, y: 7))
        p.addLine(to: CGPoint(x: 13, y: 13))
        p.addLine(to: CGPoint(x: 17, y: 16))
        stroke(p, 2)
    }

    static let settings: UIImage = make {
        let p = UIBezierPath()
        let c = CGPoint(x: 13, y: 13)
        let n = 32
        for j in 0...n {
            let a = CGFloat(j) * 2 * .pi / CGFloat(n)
            let r: CGFloat = (j % 4) < 2 ? 11 : 8.2
            let pt = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            if j == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.close()
        stroke(p, 1.7)
        stroke(UIBezierPath(ovalIn: CGRect(x: 9.5, y: 9.5, width: 7, height: 7)), 1.8)
    }
}
