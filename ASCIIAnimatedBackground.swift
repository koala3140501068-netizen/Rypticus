import SwiftUI
import ImageIO
import Combine

struct ASCIIAnimatedBackground: View {
    @StateObject private var player = ASCIIFramePlayer()

    var body: some View {
        Text(player.currentText)
            .font(.system(size: 7, weight: .regular, design: .monospaced))
            .foregroundStyle(.black.opacity(0.16))
            .lineSpacing(0)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .background(
                LinearGradient(
                    colors: [
                        Color.white,
                        Color(red: 0.94, green: 0.97, blue: 1.0),
                        Color(red: 0.98, green: 0.96, blue: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .onAppear {
                player.start(gifName: "background", sampleStep: 8)
            }
            .onDisappear {
                player.stop()
            }
    }
}

final class ASCIIFramePlayer: ObservableObject {
    @Published var currentText = ""

    private var frames: [String] = []
    private var delays: [TimeInterval] = []
    private var task: Task<Void, Never>?

    func start(gifName: String, sampleStep: Int) {
        stop()

        if let url = Bundle.main.url(forResource: gifName, withExtension: "gif"),
           let decoded = Self.decodeGIF(url: url, sampleStep: sampleStep) {
            frames = decoded.frames
            delays = decoded.delays
        } else {
            let fallback = Self.makeFallbackFrames(sampleStep: sampleStep)
            frames = fallback.frames
            delays = fallback.delays
        }

        currentText = frames.first ?? ""
        play()
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func play() {
        task = Task { [weak self] in
            guard let self else { return }
            var index = 0

            while !Task.isCancelled {
                await MainActor.run {
                    self.currentText = self.frames[index]
                }

                let delay = delays.indices.contains(index) ? delays[index] : 0.08
                try? await Task.sleep(nanoseconds: UInt64(max(delay, 0.03) * 1_000_000_000))
                index = (index + 1) % max(frames.count, 1)
            }
        }
    }
}

private extension ASCIIFramePlayer {
    static func decodeGIF(url: URL, sampleStep: Int) -> (frames: [String], delays: [TimeInterval])? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }

        let count = CGImageSourceGetCount(source)
        var frames: [String] = []
        var delays: [TimeInterval] = []

        for index in 0..<count {
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(makeASCII(from: image, sampleStep: sampleStep))
            delays.append(gifDelay(source: source, index: index))
        }

        return (frames, delays)
    }

    static func gifDelay(source: CGImageSource, index: Int) -> TimeInterval {
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
            let gifProperties = properties[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        else {
            return 0.08
        }

        let unclamped = gifProperties[kCGImagePropertyGIFUnclampedDelayTime] as? Double
        let clamped = gifProperties[kCGImagePropertyGIFDelayTime] as? Double
        return max(unclamped ?? clamped ?? 0.08, 0.03)
    }

    static func makeASCII(from image: CGImage, sampleStep: Int) -> String {
        let width = image.width
        let height = image.height
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return ""
        }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        return makeASCIIFromRGBA(pixels, width: width, height: height, sampleStep: sampleStep)
    }

    static func makeFallbackFrames(sampleStep: Int) -> (frames: [String], delays: [TimeInterval]) {
        let width = 180
        let height = 90
        let framesCount = 64
        var frames: [String] = []
        var delays: [TimeInterval] = []

        for frame in 0..<framesCount {
            let t = Double(frame) / Double(framesCount)
            let centerX = 90 + cos(t * .pi * 2) * 42
            let centerY = 45 + sin(t * .pi * 2) * 18
            var pixels = [UInt8](repeating: 255, count: width * height * 4)

            for y in 0..<height {
                for x in 0..<width {
                    let dx = (Double(x) - centerX) / 46
                    let dy = (Double(y) - centerY) / 26
                    let distance = sqrt(dx * dx + dy * dy)
                    let shade = UInt8(min(max(distance * 255, 0), 255))
                    let offset = (y * width + x) * 4
                    pixels[offset] = shade
                    pixels[offset + 1] = shade
                    pixels[offset + 2] = shade
                    pixels[offset + 3] = 255
                }
            }

            frames.append(makeASCIIFromRGBA(pixels, width: width, height: height, sampleStep: sampleStep))
            delays.append(0.07)
        }

        return (frames, delays)
    }

    static func makeASCIIFromRGBA(_ pixels: [UInt8], width: Int, height: Int, sampleStep: Int) -> String {
        var text = ""
        let levels: [[Character]] = [["0", "1"], [".", "-"], [" "]]
        let step = max(sampleStep, 1)

        for y in stride(from: 0, to: height, by: step) {
            var row = ""

            for x in stride(from: 0, to: width, by: step) {
                let offset = (y * width + x) * 4
                let r = Double(pixels[offset])
                let g = Double(pixels[offset + 1])
                let b = Double(pixels[offset + 2])
                let average = (r + g + b) / 3.0
                let levelIndex = min(Int((average / 255.0) * Double(levels.count - 1)), levels.count - 1)
                row.append(levels[levelIndex].randomElement() ?? " ")
            }

            text += row + "\n"
        }

        return text
    }
}
