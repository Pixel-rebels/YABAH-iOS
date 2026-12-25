import SwiftUI

/// Exact SVG vector wordmark extracted verbatim from `vc23`:
/// - `yaba_brand_wordmark_primary.xml` / `yaba_brand_wordmark_white.xml` (Arabic, 360x190 viewport)
/// - `yaba_brand_wordmark_primary_en.xml` / `yaba_brand_wordmark_white_en.xml` (English, 360x190 viewport)
public struct YabaBrandWordmark: View {
    private let lightOnDark: Bool
    private let isEnglish: Bool
    private let width: CGFloat
    private let height: CGFloat
    private let customColor: Color?

    public init(
        lightOnDark: Bool = false,
        isEnglish: Bool = false,
        width: CGFloat = 160,
        height: CGFloat = 74,
        customColor: Color? = nil
    ) {
        self.lightOnDark = lightOnDark
        self.isEnglish = isEnglish
        self.width = width
        self.height = height
        self.customColor = customColor
    }

    public var body: some View {
        Group {
            if let customColor {
                wordmarkShape
                    .fill(customColor, style: FillStyle(eoFill: isEnglish))
            } else if lightOnDark {
                wordmarkShape
                    .fill(YabaColors.pureWhite, style: FillStyle(eoFill: isEnglish))
            } else {
                wordmarkShape
                    .fill(
                        LinearGradient(
                            colors: [
                                YabaColors.baghdadGreenLight,
                                YabaColors.baghdadGreen,
                                YabaColors.baghdadGreenDeep
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: FillStyle(eoFill: isEnglish)
                    )
            }
        }
        .frame(width: width, height: height)
        .accessibilityLabel(isEnglish ? "YABA" : "يابه")
    }

    private var wordmarkShape: AnyShape {
        if isEnglish {
            return AnyShape(YabaEnglishWordmarkShape())
        }
        return AnyShape(YabaArabicWordmarkShape())
    }
}

private struct YabaArabicWordmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 360.0
        let sy = rect.height / 190.0
        var path = SVGPathParser.parse(Self.path1)
        path.addPath(SVGPathParser.parse(Self.path2))
        return path.applying(CGAffineTransform(scaleX: sx, y: sy))
    }

    private static let path1 = "M24.86 57.12 C25.24 56.90 25.45 56.45 26.01 56.44 C46.56 56.24 125.14 55.94 145.74 55.95 C146.39 55.95 146.71 56.33 147.20 56.52 C147.44 57.05 148.13 57.40 147.94 58.12 C145.59 67.12 135.81 100.33 133.34 109.48 C133.07 110.46 133.23 111.23 133.42 111.90 C133.60 112.57 133.80 112.99 134.43 113.42 C135.15 113.91 136.18 114.69 137.64 114.79 C141.72 115.07 153.65 115.32 158.44 115.10 C161.59 114.96 164.14 114.08 165.78 113.50 C166.92 113.10 167.37 112.72 168.06 111.73 C168.91 110.51 169.99 108.74 170.77 106.32 C172.65 100.52 177.24 83.43 179.08 77.59 C179.86 75.13 180.74 73.46 181.60 71.99 C182.44 70.56 182.99 69.96 184.15 68.97 C185.32 67.97 186.60 67.07 188.45 66.16 C190.31 65.25 192.17 64.31 195.06 63.64 C199.19 62.68 209.48 60.96 212.73 60.53 C213.36 60.45 213.68 60.91 214.15 61.10 C214.27 61.49 214.64 61.78 214.50 62.27 C211.87 71.86 201.83 107.18 198.68 117.48 C197.93 119.91 197.16 121.06 195.97 122.89 C194.77 124.72 193.82 126.32 191.67 128.23 C189.30 130.35 184.75 133.65 182.01 135.32 C179.51 136.84 178.31 137.30 175.59 138.03 C172.88 138.77 170.11 139.58 166.05 139.65 C155.37 139.83 123.09 139.69 112.79 139.12 C109.49 138.94 107.62 137.77 105.43 136.33 C103.24 134.90 101.21 132.93 99.92 130.69 C98.62 128.45 97.68 126.44 97.84 123.16 C98.01 119.48 99.29 114.89 100.95 109.05 C102.73 102.74 107.16 90.11 108.35 86.04 C108.47 85.64 108.07 85.43 107.94 85.12 C107.36 85.04 106.93 84.77 106.19 84.87 C103.15 85.27 93.88 86.58 90.04 87.48 C87.19 88.16 86.04 88.55 83.62 90.20 C81.10 91.91 77.04 95.64 75.24 97.55 C73.96 98.92 73.69 99.84 73.04 101.44 C72.39 103.03 71.41 105.02 71.44 106.94 C71.47 108.86 72.63 110.83 73.22 112.74 C74.72 113.58 75.62 114.90 77.78 115.28 C80.87 115.82 86.89 115.69 91.37 115.90 L92.13 116.66 C92.13 117.43 92.36 118.05 92.13 119.00 C91.44 121.90 89.18 130.25 88.07 133.72 C87.28 136.19 86.43 137.51 85.61 139.38 C79.51 139.47 72.57 140.14 67.11 139.65 C61.65 139.16 56.65 137.50 53.51 136.51 C51.27 135.80 50.17 134.91 48.61 133.80 C47.04 132.69 45.58 131.47 44.30 129.99 C43.02 128.51 41.90 126.95 41.08 125.09 C40.26 123.24 39.61 121.69 39.48 119.08 C39.30 115.84 39.24 110.10 40.06 106.00 C40.88 101.91 42.71 98.18 44.30 95.02 C45.88 91.85 47.63 89.63 49.37 87.41 C51.11 85.18 52.11 83.96 54.52 81.90 C57.41 79.45 61.72 75.51 66.37 72.95 C71.01 70.38 76.74 68.86 81.86 66.84 C64.10 64.24 37.75 60.61 28.06 58.96 C26.53 58.70 25.91 57.73 24.86 57.12 Z M171.36 152.88 C176.17 158.23 175.00 167.14 168.73 172.79 C162.45 178.44 153.46 178.68 148.64 173.32 C143.83 167.97 145.00 159.06 151.27 153.41 C157.55 147.76 166.54 147.52 171.36 152.88 Z"

    private static let path2 = "M215.53 18.12 L216.63 15.69 C217.01 15.58 217.28 15.35 217.80 15.34 C227.49 15.28 263.87 15.17 273.61 15.34 C274.37 15.36 274.62 16.01 275.12 16.34 C266.53 46.43 253.52 91.45 249.10 107.53 C248.72 108.89 248.62 109.75 249.10 110.89 C249.57 112.02 250.74 113.44 251.89 114.18 C253.04 114.93 254.13 115.21 255.87 115.28 C260.85 115.47 276.01 115.60 281.22 115.29 C283.57 115.16 285.15 114.28 286.53 113.50 C287.91 112.72 288.47 111.93 289.32 110.71 C290.17 109.49 290.90 108.29 291.53 106.32 C293.31 100.69 297.75 83.70 299.83 77.59 C300.95 74.32 302.29 72.25 303.80 70.39 C305.30 68.54 306.48 67.82 308.70 66.67 C310.91 65.52 313.28 64.48 316.83 63.64 C320.87 62.68 329.58 61.45 332.48 61.02 C333.07 60.94 333.44 60.88 333.89 61.10 C334.34 61.33 334.73 61.94 335.14 62.35 C329.96 80.21 323.08 105.57 319.43 116.47 C317.89 121.05 315.90 123.67 313.67 126.44 C311.45 129.21 308.66 131.07 306.32 132.78 C303.98 134.49 302.70 135.43 299.90 136.51 C297.09 137.59 294.19 138.94 289.83 139.12 C278.98 139.57 246.48 139.41 236.06 139.14 C232.84 139.06 230.83 138.35 228.55 137.52 C226.27 136.70 224.20 135.41 222.63 134.30 C221.07 133.20 220.36 132.49 219.34 131.01 C218.32 129.53 217.24 127.54 216.63 125.60 C216.01 123.66 215.55 122.15 215.71 119.61 C215.88 116.71 216.38 113.09 217.64 108.54 C222.00 92.76 233.54 53.76 241.38 26.78 C240.76 26.22 240.55 25.33 239.52 25.08 C235.44 24.07 224.69 22.23 217.39 20.83 L215.53 18.12 Z M275.01 152.88 C279.82 158.23 278.65 167.14 272.38 172.79 C266.10 178.44 257.11 178.68 252.29 173.32 C247.48 167.97 248.65 159.06 254.92 153.41 C261.20 147.76 270.19 147.52 275.01 152.88 Z M306.36 152.88 C311.17 158.23 310.00 167.14 303.73 172.79 C297.45 178.44 288.46 178.68 283.64 173.32 C278.83 167.97 280.00 159.06 286.27 153.41 C292.55 147.76 301.54 147.52 306.36 152.88 Z"
}

private struct YabaEnglishWordmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 360.0
        let sy = rect.height / 190.0
        return SVGPathParser.parse(Self.pathData).applying(CGAffineTransform(scaleX: sx, y: sy))
    }

    private static let pathData = "M204.90 67.82 L174.83 52.77 L174.83 52.27 L237.06 52.50 L241.97 53.37 L246.48 54.93 L250.16 57.01 L253.18 59.63 L255.52 62.90 L257.28 67.41 L257.72 70.27 L257.73 73.55 L256.91 78.46 L255.18 82.97 L253.16 86.24 L250.16 89.57 L245.25 93.11 L245.06 93.61 L249.47 97.71 L251.17 100.57 L252.30 104.26 L252.39 111.22 L250.73 117.77 L247.83 123.91 L245.84 126.78 L243.55 129.23 L241.57 131.03 L237.88 133.52 L231.33 136.29 L224.78 137.54 L220.68 137.71 L180.15 137.60 L178.72 136.19 L178.35 134.15 L191.53 68.64 L192.43 68.22 L204.31 68.15 Z M309.94 123.27 L281.69 123.23 L280.80 123.91 L274.81 134.96 L273.09 136.80 L271.86 137.46 L269.00 137.74 L254.67 137.72 L253.44 137.59 L252.03 136.19 L252.06 133.74 L252.85 132.10 L293.40 56.76 L295.20 54.15 L298.07 52.48 L318.13 52.33 L320.18 52.89 L321.86 55.12 L333.85 133.74 L333.33 136.19 L331.64 137.60 L330.41 137.71 L315.67 137.70 L313.63 137.17 L312.63 136.19 L311.87 134.15 L310.49 124.73 Z M146.17 123.29 L117.51 123.30 L111.05 134.96 L109.32 136.79 L107.68 137.61 L90.08 137.63 L88.85 137.01 L87.99 135.37 L88.80 132.51 L130.04 55.94 L131.84 53.70 L134.29 52.47 L154.36 52.34 L156.40 52.91 L157.76 54.31 L158.63 57.99 L169.68 131.69 L169.97 134.15 L169.67 135.78 L167.87 137.57 L166.64 137.71 L151.90 137.71 L149.85 137.17 L148.85 136.19 L148.12 134.55 L146.68 124.73 Z M53.56 67.82 L14.33 52.84 L13.85 52.26 L54.86 52.35 L56.50 52.47 L57.73 53.01 L58.66 53.90 L59.49 55.53 L68.78 84.88 L69.19 84.87 L69.75 84.19 L90.40 55.12 L92.12 53.36 L93.76 52.54 L95.40 52.35 L110.96 52.33 L113.00 52.91 L113.91 54.72 L113.48 56.35 L112.72 57.58 L76.56 108.00 L71.37 134.15 L70.04 136.60 L68.38 137.61 L50.77 137.60 L49.82 137.01 L48.99 135.78 L48.99 133.33 L53.82 109.58 L53.82 107.12 L41.19 68.64 L41.76 68.18 L53.23 68.11 Z M203.90 120.49 L220.68 120.42 L224.78 118.76 L227.81 115.72 L229.04 113.26 L229.75 109.17 L229.00 105.89 L226.83 103.66 L224.78 102.84 L219.87 102.50 L207.17 102.71 L203.76 119.00 Z M210.44 85.83 L225.19 86.03 L227.64 85.54 L229.28 84.80 L232.34 82.15 L233.90 79.28 L234.38 77.64 L234.52 75.19 L234.37 73.55 L233.55 71.91 L232.15 70.64 L229.69 69.67 L213.72 69.63 Z M305.03 75.69 L290.51 103.44 L290.29 104.62 L307.48 104.73 L308.30 104.71 L308.83 104.26 Z M141.25 75.96 L140.66 76.42 L127.96 100.98 L126.35 104.26 L126.51 104.61 L144.12 104.70 L144.81 104.26 Z"
}

private enum SVGPathParser {
    static func parse(_ d: String) -> Path {
        var path = Path()
        let tokens = tokenize(d)
        var i = 0
        var cmd: Character = "M"
        var current = CGPoint.zero

        while i < tokens.count {
            let tok = tokens[i]
            if tok.count == 1, let ch = tok.first, ch.isLetter {
                cmd = ch
                i += 1
                if cmd == "Z" || cmd == "z" {
                    path.closeSubpath()
                }
                continue
            }

            switch cmd {
            case "M":
                guard i + 1 < tokens.count,
                      let x = Double(tokens[i]),
                      let y = Double(tokens[i + 1]) else { i += 1; continue }
                current = CGPoint(x: x, y: y)
                path.move(to: current)
                cmd = "L"
                i += 2
            case "L":
                guard i + 1 < tokens.count,
                      let x = Double(tokens[i]),
                      let y = Double(tokens[i + 1]) else { i += 1; continue }
                current = CGPoint(x: x, y: y)
                path.addLine(to: current)
                i += 2
            case "C":
                guard i + 5 < tokens.count,
                      let x1 = Double(tokens[i]),
                      let y1 = Double(tokens[i + 1]),
                      let x2 = Double(tokens[i + 2]),
                      let y2 = Double(tokens[i + 3]),
                      let x = Double(tokens[i + 4]),
                      let y = Double(tokens[i + 5]) else { i += 1; continue }
                current = CGPoint(x: x, y: y)
                path.addCurve(
                    to: current,
                    control1: CGPoint(x: x1, y: y1),
                    control2: CGPoint(x: x2, y: y2)
                )
                i += 6
            default:
                i += 1
            }
        }
        return path
    }

    private static func tokenize(_ d: String) -> [String] {
        var result: [String] = []
        var buffer = ""
        for ch in d {
            if ch.isLetter {
                if !buffer.isEmpty { result.append(buffer); buffer = "" }
                result.append(String(ch))
            } else if ch == " " || ch == "," || ch == "\n" || ch == "\t" {
                if !buffer.isEmpty { result.append(buffer); buffer = "" }
            } else {
                buffer.append(ch)
            }
        }
        if !buffer.isEmpty { result.append(buffer) }
        return result
    }
}
