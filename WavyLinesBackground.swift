import SwiftUI

struct WavyLinesBackground: View {
    var touchPoint: CGPoint?
    var touchStrength: CGFloat

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate

                let xGap: CGFloat = 10
                let yGap: CGFloat = 22
                let extraWidth: CGFloat = 180
                let totalLines = Int((size.width + extraWidth) / xGap)
                let totalPoints = Int((size.height + 100) / yGap)

                let xStart = (size.width - CGFloat(totalLines) * xGap) / 2
                let yStart: CGFloat = -50

                for lineIndex in 0...totalLines {
                    var path = Path()
                    var lastPoint = CGPoint.zero
                    let baseX = xStart + CGFloat(lineIndex) * xGap

                    for pointIndex in 0...totalPoints {
                        let baseY = yStart + CGFloat(pointIndex) * yGap

                        let wave = waveOffset(
                            x: baseX,
                            y: baseY,
                            time: time
                        )

                        let touch = touchOffset(
                            point: CGPoint(x: baseX, y: baseY),
                            touchPoint: touchPoint,
                            strength: touchStrength
                        )

                        let currentPoint = CGPoint(
                            x: baseX + wave.x + touch.x,
                            y: baseY + wave.y + touch.y
                        )

                        if pointIndex == 0 {
                            path.move(to: currentPoint)
                        } else {
                            let midPoint = CGPoint(
                                x: (lastPoint.x + currentPoint.x) / 2,
                                y: (lastPoint.y + currentPoint.y) / 2
                            )

                            path.addQuadCurve(to: midPoint, control: lastPoint)
                        }

                        lastPoint = currentPoint
                    }

                    context.stroke(
                        path,
                        with: .color(Color.black.opacity(0.18)),
                        lineWidth: 1
                    )
                }
            }
        }
    }

    private func waveOffset(x: CGFloat, y: CGFloat, time: TimeInterval) -> CGPoint {
        let t = CGFloat(time)

        let n1 = sin((x * 0.018) + (t * 0.9))
        let n2 = cos((y * 0.014) + (t * 0.55))
        let n3 = sin((x + y) * 0.006 + t * 0.35)

        return CGPoint(
            x: (n1 + n3) * 16,
            y: (n2 + n3) * 10
        )
    }

    private func touchOffset(point: CGPoint, touchPoint: CGPoint?, strength: CGFloat) -> CGPoint {
        guard let touchPoint else { return .zero }

        let dx = point.x - touchPoint.x
        let dy = point.y - touchPoint.y
        let distance = max(sqrt(dx * dx + dy * dy), 1)
        let radius: CGFloat = 180

        guard distance < radius else { return .zero }

        let influence = pow(1 - distance / radius, 2) * strength
        let push: CGFloat = 72

        return CGPoint(
            x: (dx / distance) * push * influence,
            y: (dy / distance) * push * influence
        )
    }
}
