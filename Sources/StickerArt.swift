import CoreGraphics

/// Original die-cut reactions. Render a small preview or a full-size transparent PNG.
enum StickerArt {
    static let catalog = [
        ("laugh", "Cracking up", "laugh, lol, tears, haha, funny, happy"),
        ("cat", "Smitten kitten", "cat, love, heart eyes, cute, aww"),
        ("cool", "Too cool", "sun, summer, cool, sunglasses, swag"),
        ("ghost", "Oh no!", "ghost, spooky, shocked, scared, surprised, wow"),
        ("cry", "Waterworks", "cry, sob, tears, sad, please"),
        ("yes", "You got this", "star, yes, yay, win, congrats, thank you"),
        ("angry", "Boiling point", "angry, mad, fire, rage, annoyed"),
        ("sleep", "Five more minutes", "sleep, tired, good night, zzz, cat"),
        ("love", "All yours", "love, heart, hug, blush, thanks"),
        ("frog", "Hello there", "frog, hi, wave, wink, hello"),
        ("meh", "Really?", "unimpressed, meh, seriously, whatever, cat"),
        ("kiss", "Mwah", "kiss, love, heart, xoxo, bye")
    ]

    static func draw(_ id: String, size: Int) throws -> CGImage {
        guard let c = StickerInput.canvas(size, size), let i = catalog.firstIndex(where: { "art-" + $0.0 == id })
        else { throw StickerError.invalid }
        let key = catalog[i].0
        let ink = 0x2B2033, white = 0xFFFFFF, coral = 0xFF4869, blue = 0x57CEFF, gold = 0xFFCC37
        func color(_ rgb: Int) -> CGColor {
            CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        c.translateBy(x: 0, y: CGFloat(size))
        c.scaleBy(x: CGFloat(size) / 100, y: -CGFloat(size) / 100)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        func path(_ x: CGFloat, _ y: CGFloat, _ points: [[CGFloat]]) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x, y: y))
            for v in points {
                if v.count == 2 { p.addLine(to: CGPoint(x: v[0], y: v[1])) }
                else { p.addQuadCurve(to: CGPoint(x: v[2], y: v[3]), control: CGPoint(x: v[0], y: v[1])) }
            }
            return p
        }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
            CGPath(ellipseIn: CGRect(x: x-w/2, y: y-h/2, width: w, height: h), transform: nil)
        }
        func line(_ p: CGPath, _ width: CGFloat = 4, _ paint: Int = 0x2B2033) {
            c.setStrokeColor(color(paint)); c.setLineWidth(width); c.addPath(p); c.strokePath()
        }
        func fill(_ p: CGPath, _ paint: Int, _ stroke: CGFloat = 0) {
            c.setFillColor(color(paint)); c.addPath(p); c.fillPath()
            if stroke > 0 { line(p, stroke) }
        }
        func heart(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> CGPath {
            var t = CGAffineTransform(translationX: x, y: y).scaledBy(x: s, y: s)
            return path(0,-6, [[-10,-17,-12,-5],[-14,2,0,12],[14,2,12,-5],[10,-17,0,-6]]).copy(using: &t)!
        }
        func dieCut(_ p: CGPath, _ paint: Int) {
            c.saveGState()
            c.translateBy(x: 0, y: 1.2)
            line(p, 12, 0xDCD9DF)
            c.restoreGState()
            line(p, 12, white)
            fill(p, paint, 4)
        }
        let paints = [gold,0xFF9B45,0xFFB92E,white,0x82D7FF,gold,0xFF6948,0xBDA5FF,coral,0x94DF74,0xFFCF92,0xFFACC7]
        let base: CGPath
        switch key {
        case "cat","sleep","meh":
            base = path(50,24, [[62,24,66,26],[80,10,82,17],[86,32,84,43],[103,86,50,86],
                                [0,86,16,43],[13,30,18,16],[22,11,35,26],[40,24,50,24]])
        case "ghost":
            base = path(16,51, [[16,11,50,11],[84,11,84,52],[84,63,89,77],[92,94,70,79],
                                [67,76,63,81],[50,96,39,82],[34,75,30,79],[7,94,12,76],[16,62,16,51]])
        case "love": base = heart(50,47,3.2)
        case "yes":
            base = path(45,14, [[50,5,55,14],[66,34],[86,36],[95,38,88,46],[73,61],[77,82],
                                [78,90,69,85],[50,76],[30,85],[22,89,23,80],[27,60],[12,45],
                                [6,37,15,36],[35,33],[45,14]])
        case "frog":
            base = path(13,49, [[5,14,31,15],[43,15,49,29],[51,29],[62,7,80,19],
                                 [93,28,87,49],[106,86,50,86],[-5,86,13,49]])
        case "angry":
            base = path(50,90, [[-3,89,16,32],[20,43,27,44],[25,23,44,9],[47,25,62,30],
                                 [71,36,72,25],[116,86,50,90]])
        case "cool":
            let points: [[CGFloat]] = (0...24).map { index in
                let angle = CGFloat(index) * .pi / 12
                let r: CGFloat = index.isMultiple(of: 2) ? 41 : 33
                return [50 + cos(angle)*r, 50 + sin(angle)*r]
            }
            base = path(91,50,points)
        default: base = oval(50,50,76,76)
        }
        dieCut(base, paints[i])
        if ["cat","sleep","meh"].contains(key) {
            fill(path(21,36, [[22,23],[29,31]]),0xFA787F)
            fill(path(79,36, [[78,23],[71,31]]),0xFA787F)
        }
        func eye(_ x: CGFloat, _ y: CGFloat) {
            fill(oval(x,y,9,14),ink)
            fill(oval(x-1.5,y-3,3.5,4),white)
        }
        func smile(_ y: CGFloat) { line(path(40,y, [[50,y+13,60,y]]),4.5) }
        func cheeks(_ y: CGFloat) {
            for x in [CGFloat(26),74] { fill(oval(x,y,13,7),0xFF867E) }
        }
        switch key {
        case "laugh":
            line(path(23,45, [[32,29,41,42]]),5)
            line(path(59,42, [[68,29,77,45]]),5)
            let mouth = path(29,53, [[50,57,71,53],[67,79,50,79],[32,79,29,53]])
            fill(mouth,ink,3)
            c.saveGState(); c.addPath(mouth); c.clip()
            fill(oval(52,80,31,24),coral); c.restoreGState()
            for x in [CGFloat(19),81] {
                fill(oval(x,56,16,12), blue, 2.7)
                fill(oval(x-2,54,5,3),white)
            }
        case "cat":
            for x in [CGFloat(33),67] { fill(heart(x,47,1.03),coral,2.8) }
            line(path(37,65, [[42,75,50,65],[58,75,63,65]]),3.8)
        case "cool":
            for x in [CGFloat(18),53] {
                fill(path(x,39, [[x+29,39],[x+27,51],[x+25,57,x+14,57],[x+3,57,x+2,51]]),ink,3)
                line(path(x+8,49, [[x+13,43]]),3,white)
            }
            line(path(46,43, [[54,43]])); smile(63)
        case "ghost":
            eye(35,43); eye(65,43); cheeks(55)
            fill(oval(50,61,14,18),ink)
        case "cry":
            for x in [CGFloat(32),68] {
                fill(oval(x,48,23,25),ink)
                fill(oval(x-4,44,9,9),white); fill(oval(x+5,50,5,5),white)
                fill(oval(x,61,17,11),0x3286FF,2)
            }
            line(path(42,72, [[49,62,58,72]]))
        case "yes":
            eye(37,48); line(path(59,50, [[65,40,70,49]])); smile(58)
        case "angry":
            line(path(27,49, [[42,56]]),5); line(path(73,49, [[58,56]]),5)
            fill(oval(38,59,9,11),ink); fill(oval(62,59,9,11),ink)
            line(path(39,74, [[50,62,61,74]]),5)
        case "sleep":
            for x in [CGFloat(33),67] { line(path(x-8,50, [[x,62,x+8,50]])) }
            fill(oval(50,67,10,11),ink)
            let smallZ = path(62,18, [[72,18],[62,29],[72,29]])
            let largeZ = path(41,8, [[54,8],[41,21],[54,21]])
            line(smallZ,8,white); line(largeZ,9,white)
            line(smallZ,3.5); line(largeZ,4)
        case "love":
            eye(34,44); eye(66,44); cheeks(55); smile(55)
            fill(oval(28,26,13,7),white)
        case "frog":
            eye(30,35); line(path(61,37, [[68,23,77,37]]),5)
            cheeks(53); smile(56)
        case "meh":
            for x in [CGFloat(33),67] {
                fill(oval(x,52,11,10),ink)
                line(path(x-9,48, [[x+9,48]]))
            }
            line(path(42,67, [[58,67]]))
        default:
            eye(33,44); line(path(58,46, [[65,35,73,45]]),5)
            line(path(45,55, [[60,57,49,63],[62,69,45,71]]))
            fill(heart(76,66,1.05),coral,3)
        }
        guard let image = c.makeImage() else { throw StickerError.invalid }
        return image
    }
}
