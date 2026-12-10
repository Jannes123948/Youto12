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

    // MARK: Button and menu symbols (instead of text characters: those sit too high and get an underline
    // when the iOS setting "Button Shapes" is on)

    static let chevronDown: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 6, y: 10))
        p.addLine(to: CGPoint(x: 13, y: 17))
        p.addLine(to: CGPoint(x: 20, y: 10))
        stroke(p, 2.4)
    }

    static let close: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 7, y: 7))
        p.addLine(to: CGPoint(x: 19, y: 19))
        p.move(to: CGPoint(x: 19, y: 7))
        p.addLine(to: CGPoint(x: 7, y: 19))
        stroke(p, 2.2)
    }

    static let more: UIImage = make {
        for y in [6, 13, 20] as [CGFloat] {
            UIBezierPath(ovalIn: CGRect(x: 11.2, y: y - 1.8, width: 3.6, height: 3.6)).fill()
        }
    }

    static let play: UIImage = make {
        let t = UIBezierPath()
        t.move(to: CGPoint(x: 8, y: 5))
        t.addLine(to: CGPoint(x: 8, y: 21))
        t.addLine(to: CGPoint(x: 21, y: 13))
        t.close()
        t.fill()
    }

    static let pause: UIImage = make {
        UIBezierPath(roundedRect: CGRect(x: 7, y: 5, width: 4, height: 16), cornerRadius: 1).fill()
        UIBezierPath(roundedRect: CGRect(x: 15, y: 5, width: 4, height: 16), cornerRadius: 1).fill()
    }

    static let info: UIImage = make {
        stroke(UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 20, height: 20)), 2)
        UIBezierPath(ovalIn: CGRect(x: 11.8, y: 7, width: 2.4, height: 2.4)).fill()
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 13, y: 12))
        p.addLine(to: CGPoint(x: 13, y: 18.5))
        stroke(p, 2.2)
    }

    static let swap: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 4, y: 9))
        p.addLine(to: CGPoint(x: 21, y: 9))
        p.move(to: CGPoint(x: 17, y: 5))
        p.addLine(to: CGPoint(x: 21, y: 9))
        p.addLine(to: CGPoint(x: 17, y: 13))
        p.move(to: CGPoint(x: 22, y: 18))
        p.addLine(to: CGPoint(x: 5, y: 18))
        p.move(to: CGPoint(x: 9, y: 14))
        p.addLine(to: CGPoint(x: 5, y: 18))
        p.addLine(to: CGPoint(x: 9, y: 22))
        stroke(p, 2)
    }

    static let speed: UIImage = make {
        let arc = UIBezierPath(arcCenter: CGPoint(x: 13, y: 16), radius: 10, startAngle: .pi * 0.85, endAngle: .pi * 2.15, clockwise: true)
        stroke(arc, 2)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 13, y: 16))
        p.addLine(to: CGPoint(x: 18.5, y: 10))
        stroke(p, 2.2)
        UIBezierPath(ovalIn: CGRect(x: 11, y: 14, width: 4, height: 4)).fill()
    }

    static let captions: UIImage = make {
        stroke(UIBezierPath(roundedRect: CGRect(x: 2.5, y: 5.5, width: 21, height: 15), cornerRadius: 3), 2)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 6.5, y: 13))
        p.addLine(to: CGPoint(x: 11, y: 13))
        p.move(to: CGPoint(x: 13.5, y: 13))
        p.addLine(to: CGPoint(x: 19.5, y: 13))
        p.move(to: CGPoint(x: 6.5, y: 16.5))
        p.addLine(to: CGPoint(x: 15, y: 16.5))
        stroke(p, 1.8)
    }

    static let audio: UIImage = make {
        let s = UIBezierPath()
        s.move(to: CGPoint(x: 3, y: 10))
        s.addLine(to: CGPoint(x: 8, y: 10))
        s.addLine(to: CGPoint(x: 14, y: 5))
        s.addLine(to: CGPoint(x: 14, y: 21))
        s.addLine(to: CGPoint(x: 8, y: 16))
        s.addLine(to: CGPoint(x: 3, y: 16))
        s.close()
        s.fill()
        stroke(UIBezierPath(arcCenter: CGPoint(x: 14, y: 13), radius: 5, startAngle: -.pi / 3.2, endAngle: .pi / 3.2, clockwise: true), 1.8)
        stroke(UIBezierPath(arcCenter: CGPoint(x: 14, y: 13), radius: 9, startAngle: -.pi / 3.2, endAngle: .pi / 3.2, clockwise: true), 1.8)
    }

    static let share: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 9, y: 6))
        p.addLine(to: CGPoint(x: 20, y: 6))
        p.addLine(to: CGPoint(x: 20, y: 17))
        p.move(to: CGPoint(x: 20, y: 6))
        p.addLine(to: CGPoint(x: 6, y: 20))
        stroke(p, 2.2)
    }

    static let person: UIImage = make {
        stroke(UIBezierPath(ovalIn: CGRect(x: 8.5, y: 3, width: 9, height: 9)), 2)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 4, y: 23))
        p.addCurve(to: CGPoint(x: 22, y: 23), controlPoint1: CGPoint(x: 4, y: 13), controlPoint2: CGPoint(x: 22, y: 13))
        stroke(p, 2)
    }

    /// Search history entry
    static let clock: UIImage = make {
        stroke(UIBezierPath(ovalIn: CGRect(x: 3.5, y: 3.5, width: 19, height: 19)), 2)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 13, y: 8))
        p.addLine(to: CGPoint(x: 13, y: 13))
        p.addLine(to: CGPoint(x: 17, y: 15.5))
        stroke(p, 2)
    }

    /// Put a suggestion into the search field (arrow to the top left, like on YouTube)
    static let arrowUpLeft: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 20, y: 20))
        p.addLine(to: CGPoint(x: 7, y: 7))
        p.move(to: CGPoint(x: 7, y: 16))
        p.addLine(to: CGPoint(x: 7, y: 7))
        p.addLine(to: CGPoint(x: 16, y: 7))
        stroke(p, 2.2)
    }

    /// Download: arrow down onto a line
    static let download: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 13, y: 4))
        p.addLine(to: CGPoint(x: 13, y: 17))
        p.move(to: CGPoint(x: 7.5, y: 11.5))
        p.addLine(to: CGPoint(x: 13, y: 17))
        p.addLine(to: CGPoint(x: 18.5, y: 11.5))
        p.move(to: CGPoint(x: 5, y: 22))
        p.addLine(to: CGPoint(x: 21, y: 22))
        stroke(p, 2.2)
    }

    /// Folder (downloads)
    static let folder: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 3, y: 7))
        p.addLine(to: CGPoint(x: 3, y: 21))
        p.addLine(to: CGPoint(x: 23, y: 21))
        p.addLine(to: CGPoint(x: 23, y: 9))
        p.addLine(to: CGPoint(x: 12, y: 9))
        p.addLine(to: CGPoint(x: 10, y: 6))
        p.addLine(to: CGPoint(x: 4, y: 6))
        p.close()
        stroke(p, 2)
    }

    /// Two arrows in a loop (repeat)
    static let repeatIcon: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 5, y: 13))
        p.addLine(to: CGPoint(x: 5, y: 10))
        p.addArc(withCenter: CGPoint(x: 9, y: 10), radius: 4, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        p.addLine(to: CGPoint(x: 20, y: 6))
        p.move(to: CGPoint(x: 17, y: 3))
        p.addLine(to: CGPoint(x: 20, y: 6))
        p.addLine(to: CGPoint(x: 17, y: 9))
        p.move(to: CGPoint(x: 21, y: 13))
        p.addLine(to: CGPoint(x: 21, y: 16))
        p.addArc(withCenter: CGPoint(x: 17, y: 16), radius: 4, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: 6, y: 20))
        p.move(to: CGPoint(x: 9, y: 17))
        p.addLine(to: CGPoint(x: 6, y: 20))
        p.addLine(to: CGPoint(x: 9, y: 23))
        stroke(p, 2.1)
    }

    /// Lightning (download now)
    static let bolt: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 15, y: 2))
        p.addLine(to: CGPoint(x: 6, y: 14.5))
        p.addLine(to: CGPoint(x: 12.5, y: 14.5))
        p.addLine(to: CGPoint(x: 10.5, y: 24))
        p.addLine(to: CGPoint(x: 20, y: 11))
        p.addLine(to: CGPoint(x: 13.5, y: 11))
        p.close()
        p.fill()
    }

    /// Menu symbol for the short text codes used in `MenuEntry.icon`
    static func menu(_ code: String) -> UIImage? {
        switch code {
        case "⚙": return settings
        case "⏱": return speed
        case "💬": return captions
        case "ℹ︎", "ℹ": return info
        case "⇄": return swap
        case "🔊": return audio
        case "↗︎", "↗": return share
        case "👤": return person
        case "⬇": return download
        case "🔁": return repeatIcon
        case "⚡": return bolt
        case "✕": return close
        default: return nil
        }
    }

    /// Image button in white, centered (no text, so no underline and no wrong height).
    static func set(_ button: UIButton, _ image: UIImage) {
        button.setTitle(nil, for: .normal)
        button.setImage(image, for: .normal)
        button.tintColor = .white
        button.imageView?.contentMode = .scaleAspectFit
        button.contentVerticalAlignment = .center
        button.contentHorizontalAlignment = .center
    }
}
