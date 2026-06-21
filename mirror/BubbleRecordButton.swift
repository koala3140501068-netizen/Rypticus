import SwiftUI

struct BubbleRecordButton: View {
    var onStartRecording: () -> Void
    var onStopRecording: () -> Void
    var onOpenArchive: () -> Void

    @State private var isPressed = false
    @State private var isRecording = false
    @State private var dragOffset: CGSize = .zero
    @State private var pendingStart: DispatchWorkItem?

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: isPressed ? 104 : 82, height: isPressed ? 104 : 82)
                .overlay(
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [
                                        Color.blue.opacity(0.75),
                                        Color.blue.opacity(0.75)
                                    ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: isPressed ? 10 : 7
                        )
                )
                .shadow(color: .blue.opacity(isPressed ? 0.35 : 0.18), radius: isPressed ? 28 : 14)

            Circle()
                .fill(Color.white.opacity(0.82))
                .frame(width: isPressed ? 42 : 34, height: isPressed ? 42 : 34)
                .overlay(
                    Circle()
                        .fill(isRecording ? Color.blue.opacity(0.82) : Color.white.opacity(0.15))
                        .frame(width: isRecording ? 22 : 10, height: isRecording ? 22 : 10)
                )
        }
        .frame(width: isPressed ? 96 : 76, height: isPressed ? 96 : 76)
        .scaleEffect(isPressed ? 1.08 : 1)
        .offset(
            x: limitedDrag.width * 0.45,
            y: limitedDrag.height
        )
        .shadow(
            color: .blue.opacity(isPressed ? 0.28 : 0.12),
            radius: isPressed ? 28 : 14,
            x: 0,
            y: 12
        )
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    dragOffset = value.translation

                    if !isPressed {
                        isPressed = true
                        scheduleRecordingStart()
                    }

                    if isRecording && value.translation.height < -150 {
                        onOpenArchive()
                    }
                }
                .onEnded { _ in
                    pendingStart?.cancel()
                    pendingStart = nil

                    if isRecording {
                        isRecording = false
                        onStopRecording()
                    }

                    withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                        isPressed = false
                        dragOffset = .zero
                    }
                }
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.68), value: isPressed)
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: dragOffset)
    }
    private var limitedDrag: CGSize {
        CGSize(
            width: max(-50, min(50, dragOffset.width)),
            height: max(-190, min(36, dragOffset.height))
        )
    }
    private func scheduleRecordingStart() {
        let workItem = DispatchWorkItem {
            isRecording = true
            onStartRecording()
        }

        pendingStart?.cancel()
        pendingStart = workItem

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: workItem)
    }
}
