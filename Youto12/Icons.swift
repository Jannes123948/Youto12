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

    /// Drawn in a 24 × 24 grid and scaled to `size` (sharp at every size, for the player's big buttons)
    static func vec(_ size: CGFloat, _ draw: () -> Void) -> UIImage {
        let r = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let img = r.image { ctx in
            ctx.cgContext.scaleBy(x: size / 24, y: size / 24)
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

    static let settings: UIImage = vec(26, drawGear)

    // MARK: Button and menu symbols (instead of text characters: those sit too high and get an underline
    // when the iOS setting "Button Shapes" is on)

    static let chevronDown: UIImage = vec(26, drawChevronDown)

    static let close: UIImage = make {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 7, y: 7))
        p.addLine(to: CGPoint(x: 19, y: 19))
        p.move(to: CGPoint(x: 19, y: 7))
        p.addLine(to: CGPoint(x: 7, y: 19))
        stroke(p, 2.2)
    }

    static let more: UIImage = vec(26, drawMore)

    static let play: UIImage = vec(26, drawPlay)

    static let pause: UIImage = vec(26, drawPause)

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

    static let captions: UIImage = vec(26, drawCC)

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

    static let share: UIImage = vec(26, drawShare)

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

    // MARK: Player and action symbols (24 grid, outlined like the usual video apps)

    /// Gear with eight rounded teeth and a round hole
    static let drawGear: () -> Void = {
        let c = CGPoint(x: 12, y: 12)
        let teeth = 8
        let outer: CGFloat = 10.2, inner: CGFloat = 7.6
        let step = 2 * CGFloat.pi / CGFloat(teeth)
        let p = UIBezierPath()
        for i in 0..<teeth {
            let a = CGFloat(i) * step - .pi / 2
            let pts: [(CGFloat, CGFloat)] = [(a - step * 0.5, inner), (a - step * 0.22, inner),
                                             (a - step * 0.15, outer), (a + step * 0.15, outer),
                                             (a + step * 0.22, inner)]
            for (j, (ang, r)) in pts.enumerated() {
                let pt = CGPoint(x: c.x + cos(ang) * r, y: c.y + sin(ang) * r)
                if i == 0 && j == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        p.close()
        stroke(p, 1.9)
        stroke(UIBezierPath(ovalIn: CGRect(x: 8.6, y: 8.6, width: 6.8, height: 6.8)), 1.9)
    }

    /// "CC" in a rounded box
    static let drawCC: () -> Void = {
        stroke(UIBezierPath(roundedRect: CGRect(x: 2, y: 4.5, width: 20, height: 15), cornerRadius: 2.5), 1.9)
        for x in [8.2, 15.4] as [CGFloat] {
            let arc = UIBezierPath(arcCenter: CGPoint(x: x, y: 12), radius: 3, startAngle: .pi * 0.28,
                                   endAngle: -.pi * 0.28, clockwise: true)
            stroke(arc, 1.9)
        }
    }

    static let drawChevronDown: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 5, y: 9))
        p.addLine(to: CGPoint(x: 12, y: 16))
        p.addLine(to: CGPoint(x: 19, y: 9))
        stroke(p, 2.2)
    }

    /// three dots side by side
    static let drawMore: () -> Void = {
        for x in [5, 12, 19] as [CGFloat] {
            UIBezierPath(ovalIn: CGRect(x: x - 2, y: 10, width: 4, height: 4)).fill()
        }
    }

    static let drawPlay: () -> Void = {
        let t = UIBezierPath()
        t.move(to: CGPoint(x: 7, y: 4.5))
        t.addLine(to: CGPoint(x: 7, y: 19.5))
        t.addLine(to: CGPoint(x: 19.5, y: 12))
        t.close()
        t.lineJoinStyle = .round
        t.lineWidth = 2
        t.fill()
        t.stroke()
    }

    static let drawPause: () -> Void = {
        UIBezierPath(roundedRect: CGRect(x: 6, y: 4.5, width: 4.2, height: 15), cornerRadius: 1.3).fill()
        UIBezierPath(roundedRect: CGRect(x: 13.8, y: 4.5, width: 4.2, height: 15), cornerRadius: 1.3).fill()
    }

    /// back to the start / previous video: bar + triangle to the left
    static let drawPrevious: () -> Void = {
        UIBezierPath(roundedRect: CGRect(x: 5, y: 5.5, width: 2.4, height: 13), cornerRadius: 1).fill()
        let t = UIBezierPath()
        t.move(to: CGPoint(x: 19, y: 5.5))
        t.addLine(to: CGPoint(x: 19, y: 18.5))
        t.addLine(to: CGPoint(x: 8.8, y: 12))
        t.close()
        t.lineJoinStyle = .round
        t.lineWidth = 1.5
        t.fill()
        t.stroke()
    }

    static let drawNext: () -> Void = {
        UIBezierPath(roundedRect: CGRect(x: 16.6, y: 5.5, width: 2.4, height: 13), cornerRadius: 1).fill()
        let t = UIBezierPath()
        t.move(to: CGPoint(x: 5, y: 5.5))
        t.addLine(to: CGPoint(x: 5, y: 18.5))
        t.addLine(to: CGPoint(x: 15.2, y: 12))
        t.close()
        t.lineJoinStyle = .round
        t.lineWidth = 1.5
        t.fill()
        t.stroke()
    }

    /// full screen: arrows to the top left and the bottom right
    static let drawEnterFull: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 4, y: 10)); p.addLine(to: CGPoint(x: 4, y: 4)); p.addLine(to: CGPoint(x: 10, y: 4))
        p.move(to: CGPoint(x: 4, y: 4)); p.addLine(to: CGPoint(x: 10.5, y: 10.5))
        p.move(to: CGPoint(x: 20, y: 14)); p.addLine(to: CGPoint(x: 20, y: 20)); p.addLine(to: CGPoint(x: 14, y: 20))
        p.move(to: CGPoint(x: 20, y: 20)); p.addLine(to: CGPoint(x: 13.5, y: 13.5))
        stroke(p, 2)
    }

    /// leave full screen: arrows pointing inwards (top right and bottom left)
    static let drawExitFull: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 14, y: 4)); p.addLine(to: CGPoint(x: 14, y: 10)); p.addLine(to: CGPoint(x: 20, y: 10))
        p.move(to: CGPoint(x: 14, y: 10)); p.addLine(to: CGPoint(x: 20.5, y: 3.5))
        p.move(to: CGPoint(x: 10, y: 20)); p.addLine(to: CGPoint(x: 10, y: 14)); p.addLine(to: CGPoint(x: 4, y: 14))
        p.move(to: CGPoint(x: 10, y: 14)); p.addLine(to: CGPoint(x: 3.5, y: 20.5))
        stroke(p, 2)
    }

    /// thumb up (outline): cuff on the left, hand with the thumb up
    static let drawThumbUp: () -> Void = {
        stroke(UIBezierPath(roundedRect: CGRect(x: 2.8, y: 10, width: 3.8, height: 10.5), cornerRadius: 1), 1.8)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 6.6, y: 10.5))
        p.addLine(to: CGPoint(x: 10.6, y: 3.6))
        p.addCurve(to: CGPoint(x: 13.4, y: 6), controlPoint1: CGPoint(x: 12.2, y: 3.2), controlPoint2: CGPoint(x: 13.8, y: 4.3))
        p.addLine(to: CGPoint(x: 12.6, y: 9.4))
        p.addLine(to: CGPoint(x: 18.6, y: 9.4))
        p.addCurve(to: CGPoint(x: 20.8, y: 12), controlPoint1: CGPoint(x: 20.2, y: 9.4), controlPoint2: CGPoint(x: 21.1, y: 10.7))
        p.addLine(to: CGPoint(x: 19.4, y: 18.6))
        p.addCurve(to: CGPoint(x: 17.2, y: 20.5), controlPoint1: CGPoint(x: 19.1, y: 19.8), controlPoint2: CGPoint(x: 18.3, y: 20.5))
        p.addLine(to: CGPoint(x: 6.6, y: 20.5))
        stroke(p, 1.8)
    }

    static let drawThumbDown: () -> Void = {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.translateBy(x: 24, y: 24)
        ctx.rotate(by: .pi)
        drawThumbUp()
        ctx.restoreGState()
    }

    /// speech bubble with lines (comments)
    static let drawComment: () -> Void = {
        let p = UIBezierPath(roundedRect: CGRect(x: 3, y: 3.5, width: 18, height: 13.5), cornerRadius: 2.5)
        stroke(p, 1.8)
        let tail = UIBezierPath()
        tail.move(to: CGPoint(x: 7, y: 17))
        tail.addLine(to: CGPoint(x: 7, y: 21))
        tail.addLine(to: CGPoint(x: 11.5, y: 17))
        stroke(tail, 1.8)
        let lines = UIBezierPath()
        lines.move(to: CGPoint(x: 7, y: 8.5)); lines.addLine(to: CGPoint(x: 17, y: 8.5))
        lines.move(to: CGPoint(x: 7, y: 12)); lines.addLine(to: CGPoint(x: 14, y: 12))
        stroke(lines, 1.8)
    }

    static let drawBookmark: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 6, y: 3.5))
        p.addLine(to: CGPoint(x: 18, y: 3.5))
        p.addLine(to: CGPoint(x: 18, y: 20.5))
        p.addLine(to: CGPoint(x: 12, y: 16))
        p.addLine(to: CGPoint(x: 6, y: 20.5))
        p.close()
        stroke(p, 1.9)
    }

    static let drawBookmarkFilled: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 6, y: 3.5))
        p.addLine(to: CGPoint(x: 18, y: 3.5))
        p.addLine(to: CGPoint(x: 18, y: 20.5))
        p.addLine(to: CGPoint(x: 12, y: 16))
        p.addLine(to: CGPoint(x: 6, y: 20.5))
        p.close()
        p.lineJoinStyle = .round
        p.lineWidth = 1.9
        p.fill()
        p.stroke()
    }

    /// curved arrow to the right (share)
    static let drawShare: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 13, y: 4.5))
        p.addLine(to: CGPoint(x: 21, y: 11.5))
        p.addLine(to: CGPoint(x: 13, y: 18.5))
        p.addLine(to: CGPoint(x: 13, y: 14.6))
        p.addCurve(to: CGPoint(x: 3, y: 19.5), controlPoint1: CGPoint(x: 8.5, y: 14.4), controlPoint2: CGPoint(x: 5.2, y: 16.2))
        p.addCurve(to: CGPoint(x: 13, y: 8.4), controlPoint1: CGPoint(x: 3.6, y: 12.5), controlPoint2: CGPoint(x: 7.4, y: 8.8))
        p.close()
        stroke(p, 1.8)
    }

    static let drawHeart: () -> Void = {
        stroke(heartPath(), 1.9)
    }

    static let drawHeartFilled: () -> Void = {
        heartPath().fill()
    }

    private static func heartPath() -> UIBezierPath {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 12, y: 20.5))
        p.addCurve(to: CGPoint(x: 2.8, y: 9), controlPoint1: CGPoint(x: 6, y: 16), controlPoint2: CGPoint(x: 2.8, y: 13))
        p.addCurve(to: CGPoint(x: 7.6, y: 3.8), controlPoint1: CGPoint(x: 2.8, y: 5.8), controlPoint2: CGPoint(x: 5, y: 3.8))
        p.addCurve(to: CGPoint(x: 12, y: 6.6), controlPoint1: CGPoint(x: 9.6, y: 3.8), controlPoint2: CGPoint(x: 11.2, y: 5))
        p.addCurve(to: CGPoint(x: 16.4, y: 3.8), controlPoint1: CGPoint(x: 12.8, y: 5), controlPoint2: CGPoint(x: 14.4, y: 3.8))
        p.addCurve(to: CGPoint(x: 21.2, y: 9), controlPoint1: CGPoint(x: 19, y: 3.8), controlPoint2: CGPoint(x: 21.2, y: 5.8))
        p.addCurve(to: CGPoint(x: 12, y: 20.5), controlPoint1: CGPoint(x: 21.2, y: 13), controlPoint2: CGPoint(x: 18, y: 16))
        p.close()
        return p
    }

    static let drawClose: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 5, y: 5)); p.addLine(to: CGPoint(x: 19, y: 19))
        p.move(to: CGPoint(x: 19, y: 5)); p.addLine(to: CGPoint(x: 5, y: 19))
        stroke(p, 2.2)
    }

    /// circular arrow: play again from the start
    static let drawReplay: () -> Void = {
        let p = UIBezierPath(arcCenter: CGPoint(x: 12, y: 13), radius: 7.5, startAngle: -.pi / 2, endAngle: .pi * 1.2, clockwise: true)
        stroke(p, 2.2)
        let a = UIBezierPath()
        a.move(to: CGPoint(x: 9, y: 2.5))
        a.addLine(to: CGPoint(x: 12.5, y: 5.5))
        a.addLine(to: CGPoint(x: 9, y: 8.5))
        stroke(a, 2.2)
    }

    static let drawBack: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 15, y: 4.5))
        p.addLine(to: CGPoint(x: 7.5, y: 12))
        p.addLine(to: CGPoint(x: 15, y: 19.5))
        stroke(p, 2.4)
    }

    static let drawSearch: () -> Void = {
        stroke(UIBezierPath(ovalIn: CGRect(x: 3.5, y: 3.5, width: 13, height: 13)), 2.1)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 15.2, y: 15.2))
        p.addLine(to: CGPoint(x: 20.5, y: 20.5))
        stroke(p, 2.1)
    }

    static let drawDownload: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 12, y: 3.5))
        p.addLine(to: CGPoint(x: 12, y: 15))
        p.move(to: CGPoint(x: 7, y: 10.5))
        p.addLine(to: CGPoint(x: 12, y: 15.5))
        p.addLine(to: CGPoint(x: 17, y: 10.5))
        p.move(to: CGPoint(x: 4.5, y: 20))
        p.addLine(to: CGPoint(x: 19.5, y: 20))
        stroke(p, 1.9)
    }

    static let drawCheck: () -> Void = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 4.5, y: 12.5))
        p.addLine(to: CGPoint(x: 9.5, y: 17.5))
        p.addLine(to: CGPoint(x: 19.5, y: 6.5))
        stroke(p, 2.2)
    }

    static let thumbUp: UIImage = vec(26, drawThumbUp)
    static let thumbDown: UIImage = vec(26, drawThumbDown)
    static let comment: UIImage = vec(26, drawComment)
    static let bookmark: UIImage = vec(26, drawBookmark)
    static let bookmarkFilled: UIImage = vec(26, drawBookmarkFilled)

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
    static func set(_ button: UIButton, _ image: UIImage, tint: UIColor = .white) {
        button.setTitle(nil, for: .normal)
        button.setImage(image, for: .normal)
        button.tintColor = tint
        button.imageView?.contentMode = .scaleAspectFit
        button.contentVerticalAlignment = .center
        button.contentHorizontalAlignment = .center
    }
}
