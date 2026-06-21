import AVFoundation
import Combine
import Speech
import SwiftUI
import UIKit

struct RecordItem: Codable, Identifiable {
    let id: UUID
    let date: Date
    let promptText: String
    let followUpText: String
    let duration: String
    let audioURL: URL?
    var transcript: String
    var emotionSummary: String
    var eventSummary: String
    var aiReflection: String
    var memoryTags: [String]
    var memorySentence: String

    init(
        id: UUID = UUID(),
        date: Date,
        promptText: String,
        followUpText: String,
        duration: String,
        audioURL: URL?,
        transcript: String,
        emotionSummary: String,
        eventSummary: String,
        aiReflection: String,
        memoryTags: [String],
        memorySentence: String
    ) {
        self.id = id
        self.date = date
        self.promptText = promptText
        self.followUpText = followUpText
        self.duration = duration
        self.audioURL = audioURL
        self.transcript = transcript
        self.emotionSummary = emotionSummary
        self.eventSummary = eventSummary
        self.aiReflection = aiReflection
        self.memoryTags = memoryTags
        self.memorySentence = memorySentence
    }
}

struct ContentView: View {
    @State private var currentPrompt: PromptItem?
    @State private var showFollowUp = false
    @State private var showArchive = false
    @State private var selectedMemoryTag: String?
    @State private var records: [RecordItem] = []
    @State private var backgroundTouchPoint: CGPoint?
    @State private var backgroundTouchStrength: CGFloat = 0
    @State private var lastBackgroundHapticPoint: CGPoint?
    @State private var lastBackgroundHapticDate = Date.distantPast
    @State private var recordingPrompt: PromptItem?
    @StateObject private var audioRecorder = MirrorAudioRecorder()

    private let archiveStore = MirrorArchiveStore()
    private let mirrorTitleOpacity = 0.62
    private let backgroundTouchYOffset: CGFloat = 90
    private let backgroundHapticDistance: CGFloat = 24
    private let backgroundHapticInterval: TimeInterval = 0.09

    var body: some View {
        ZStack {
            ASCIIAnimatedBackground()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            WavyLinesBackground(
                touchPoint: backgroundTouchPoint,
                touchStrength: backgroundTouchStrength
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 18) {
                Text("mirror")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(Color(red: 0.24, green: 0.24, blue: 0.24).opacity(mirrorTitleOpacity))
                Spacer()

                Text(displayText)
                    .font(.system(size: 42, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineSpacing(8)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            showFollowUp.toggle()
                        }
                    }

                Spacer()
                Spacer()
            }
            .padding(24)

            VStack {
                Spacer()

                ArchivePeekView(records: records)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                    .onTapGesture {
                        showArchive = true
                    }
                    .gesture(
                        DragGesture(minimumDistance: 20)
                            .onEnded { value in
                                if value.translation.height < -20 {
                                    showArchive = true
                                }
                            }
                    )
            }

            VStack {
                Spacer()

                BubbleRecordButton(
                    onStartRecording: {
                        beginRecording()
                    },
                    onStopRecording: {
                        finishRecording()
                    },
                    onOpenArchive: {
                        showArchive = true
                    }
                )
                .padding(.bottom, 220)
            }
            .frame(maxWidth: .infinity)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    backgroundTouchPoint = CGPoint(
                        x: value.location.x,
                        y: value.location.y + backgroundTouchYOffset
                    )
                    backgroundTouchStrength = 1
                    triggerBackgroundHaptic(at: value.location)
                }
                .onEnded { _ in
                    withAnimation(.easeOut(duration: 0.35)) {
                        backgroundTouchPoint = nil
                        backgroundTouchStrength = 0
                        lastBackgroundHapticPoint = nil
                    }
                }
        )
        .onAppear {
            loadArchivedRecords()
            loadRandomPrompt()
            MirrorLiveActivityController.startWeatherIntervention()
        }
        .onOpenURL { url in
            handleIncomingURL(url)
        }
        .sheet(isPresented: $showArchive) {
            ArchiveView(records: $records)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(
            isPresented: Binding(
                get: { selectedMemoryTag != nil },
                set: { isPresented in
                    if !isPresented {
                        selectedMemoryTag = nil
                    }
                }
            )
        ) {
            MemoryTagView(tag: selectedMemoryTag ?? "", records: records)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var displayText: String {
        guard let currentPrompt else { return "..." }
        return showFollowUp ? currentPrompt.followUpText : currentPrompt.primaryText
    }

    private func beginRecording() {
        let prompt = currentPrompt ?? MirrorPromptStore.scheduledPrompt()

        currentPrompt = prompt
        recordingPrompt = prompt
        audioRecorder.startRecording()
    }

    private func finishRecording() {
        guard let recording = audioRecorder.stopRecording() else {
            recordingPrompt = nil
            return
        }

        let prompt = recordingPrompt ?? currentPrompt ?? MirrorPromptStore.scheduledPrompt()

        let record = RecordItem(
            date: Date(),
            promptText: prompt.primaryText,
            followUpText: prompt.followUpText,
            duration: Self.formattedDuration(recording.duration),
            audioURL: recording.url,
            transcript: "正在转写这段录音...",
            emotionSummary: "等待转写完成后整理。",
            eventSummary: "等待转写完成后整理。",
            aiReflection: "AI 正在准备介入。",
            memoryTags: [],
            memorySentence: "这条记录处理完成后，会留下一个未来可以回看的入口。"
        )

        records.insert(record, at: 0)
        saveArchivedRecords()
        recordingPrompt = nil

        Task {
            await processRecording(recordID: record.id, prompt: prompt, recording: recording)
        }
    }

    private func processRecording(recordID: UUID, prompt: PromptItem, recording: MirrorAudioRecording) async {
        do {
            let result = try await MirrorAIService().process(recording: recording, prompt: prompt)
            updateRecord(withID: recordID) { record in
                record.transcript = result.transcript
                record.emotionSummary = result.emotionSummary
                record.eventSummary = result.eventSummary
                record.aiReflection = result.aiReflection
                record.memoryTags = result.memoryTags
                record.memorySentence = result.memorySentence
            }
            MirrorLiveActivityController.updateWeatherIntervention()
        } catch {
            updateRecord(withID: recordID) { record in
                record.transcript = "录音已保存，但 AI 处理失败：\(error.localizedDescription)"
                record.emotionSummary = "暂时没有生成。"
                record.eventSummary = "暂时没有生成。"
                record.aiReflection = "检查网络、API key、转写接口是否支持音频上传后，再重新运行。"
                record.memoryTags = []
                record.memorySentence = "这条记录还没有形成可回看的记忆线索。"
            }
        }
    }

    private func updateRecord(withID id: UUID, _ update: (inout RecordItem) -> Void) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        update(&records[index])
        saveArchivedRecords()
    }

    private func loadArchivedRecords() {
        records = archiveStore.load()
    }

    private func saveArchivedRecords() {
        archiveStore.save(records)
    }

    private static func formattedDuration(_ interval: TimeInterval) -> String {
        let totalSeconds = max(0, Int(interval.rounded()))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private func loadRandomPrompt() {
        currentPrompt = MirrorPromptStore.scheduledPrompt()
        showFollowUp = false
    }

    private func handleIncomingURL(_ url: URL) {
        guard url.scheme == "mirror" else { return }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

        switch url.host {
        case "wake":
            let periodValue = components?.queryItems?.first { $0.name == "period" }?.value
            let period = periodValue.flatMap(MirrorPeriod.init(rawValue:))
            let prompt = MirrorPromptStore.scheduledPrompt(period: period)

            currentPrompt = prompt
            showFollowUp = false
            MirrorLiveActivityController.startWeatherIntervention()

        case "prompt":
            let idValue = components?.queryItems?.first { $0.name == "id" }?.value
            let followUpValue = components?.queryItems?.first { $0.name == "followUp" }?.value

            if let idValue, let id = Int(idValue), let prompt = MirrorPromptStore.prompt(withID: id) {
                currentPrompt = prompt
            } else {
                currentPrompt = MirrorPromptStore.scheduledPrompt()
            }

            showFollowUp = followUpValue != "0"

        case "memory":
            selectedMemoryTag = components?.queryItems?.first { $0.name == "tag" }?.value

        default:
            break
        }
    }

    private func triggerBackgroundHaptic(at point: CGPoint) {
        let now = Date()

        if let lastBackgroundHapticPoint {
            let dx = point.x - lastBackgroundHapticPoint.x
            let dy = point.y - lastBackgroundHapticPoint.y
            let distance = sqrt(dx * dx + dy * dy)

            guard distance >= backgroundHapticDistance else { return }
        }

        guard now.timeIntervalSince(lastBackgroundHapticDate) >= backgroundHapticInterval else { return }

        lastBackgroundHapticPoint = point
        lastBackgroundHapticDate = now

        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred(intensity: 0.82)
    }
}

struct ArchivePeekView: View {
    let records: [RecordItem]

    var body: some View {
        VStack(spacing: 12) {
            Capsule()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 34, height: 5)
                .padding(.top, 10)

            Text("记录")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color.primary.opacity(0.72))

            ZStack(alignment: .top) {
                if records.isEmpty {
                    Text("向上拉查看记录")
                        .font(.subheadline)
                        .foregroundStyle(.secondary.opacity(0.58))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color.white.opacity(0.36))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.top, 10)
                } else {
                    ForEach(Array(records.prefix(3).enumerated()), id: \.element.id) { index, record in
                        ArchivePeekCard(record: record, depth: index)
                    }
                }
            }
            .frame(height: 112, alignment: .top)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .frame(height: 184, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(.secondarySystemBackground).opacity(0.92))
                .shadow(color: .black.opacity(0.08), radius: 22, x: 0, y: 10)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.58), lineWidth: 1)
        )
    }
}

private struct ArchivePeekCard: View {
    let record: RecordItem
    let depth: Int

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.promptText)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.primary.opacity(isTopCard ? 0.88 : 0.42))
                    .lineLimit(1)

                Text(record.followUpText)
                    .font(.caption)
                    .foregroundStyle(Color.secondary.opacity(isTopCard ? 0.72 : 0.34))
                    .lineLimit(1)
            }

            Spacer()

            Text(record.duration)
                .font(.caption)
                .foregroundStyle(Color.secondary.opacity(isTopCard ? 0.72 : 0.34))
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isTopCard ? 0.86 : 0.42), lineWidth: 1)
        )
        .shadow(color: .black.opacity(isTopCard ? 0.055 : 0.025), radius: isTopCard ? 14 : 8, x: 0, y: 6)
        .scaleEffect(1 - CGFloat(depth) * 0.025, anchor: .top)
        .offset(y: CGFloat(depth) * 26)
        .opacity(isTopCard ? 1 : 0.72 - Double(depth - 1) * 0.18)
        .zIndex(Double(10 - depth))
    }

    private var isTopCard: Bool {
        depth == 0
    }

    private var cardBackground: some ShapeStyle {
        isTopCard ? Color(.systemBackground) : Color.white.opacity(0.5)
    }
}

struct ArchiveView: View {
    @Binding var records: [RecordItem]

    var body: some View {
        NavigationStack {
            VStack {
                Spacer()

                if records.isEmpty {
                    Text("还没有记录")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 36)
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(records) { record in
                                NavigationLink {
                                    RecordDetailView(record: record)
                                } label: {
                                    RecordCardView(record: record)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("记录")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct RecordCardView: View {
    let record: RecordItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(record.promptText)
                    .font(.headline)

                Spacer()

                Text(record.duration)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(record.date, style: .date)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct RecordDetailView: View {
    let record: RecordItem

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(record.promptText)
                    .font(.largeTitle)
                    .fontWeight(.bold)

                if let audioURL = record.audioURL {
                    DetailSection(title: "音频", text: "\(audioURL.lastPathComponent) · \(record.duration)")
                }

                DetailSection(title: "转写", text: record.transcript)
                DetailSection(title: "情绪", text: record.emotionSummary)
                DetailSection(title: "事件", text: record.eventSummary)
                DetailSection(title: "整理", text: record.aiReflection)
                MemoryTagsSection(record: record)
            }
            .padding(24)
        }
        .navigationTitle("记录与整理")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MemoryTagsSection: View {
    let record: RecordItem

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("记忆")
                .font(.headline)

            if record.memoryTags.isEmpty {
                Text(record.memorySentence)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineSpacing(5)
            } else {
                FlowTags(tags: record.memoryTags)

                Text(record.memorySentence)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineSpacing(5)
            }
        }
    }
}

struct MemoryTagView: View {
    let tag: String
    let records: [RecordItem]

    private var matchingRecords: [RecordItem] {
        records.filter { record in
            record.memoryTags.contains(tag)
            || record.emotionSummary.contains(tag)
            || record.eventSummary.contains(tag)
            || record.aiReflection.contains(tag)
            || record.transcript.contains(tag)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(tag)
                        .font(.largeTitle.weight(.bold))

                    if matchingRecords.isEmpty {
                        Text("这个词还没有可回看的记录。")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(matchingRecords) { record in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(record.memorySentence)
                                    .font(.headline)
                                    .foregroundStyle(.primary.opacity(0.82))

                                Text(record.transcript)
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(4)
                                    .lineSpacing(4)

                                HStack {
                                    Text(record.date, style: .date)
                                    Text(record.duration)
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary.opacity(0.8))
                            }
                            .padding(16)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(24)
            }
            .navigationTitle("回忆链接")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct FlowTags: View {
    let tags: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(.tertiarySystemBackground), in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                    )
            }
        }
    }
}

struct DetailSection: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)

            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .lineSpacing(5)
        }
    }
}

struct MirrorAudioRecording {
    let url: URL
    let duration: TimeInterval
}

private struct MirrorArchiveStore {
    private let fileManager = FileManager.default

    private var archiveURL: URL {
        documentsDirectory
            .appendingPathComponent("Archive", isDirectory: true)
            .appendingPathComponent("records.json")
    }

    private var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    func load() -> [RecordItem] {
        do {
            let url = archiveURL
            guard fileManager.fileExists(atPath: url.path) else { return [] }

            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([RecordItem].self, from: data)
        } catch {
            print("读取记录归档失败: \(error.localizedDescription)")
            return []
        }
    }

    func save(_ records: [RecordItem]) {
        do {
            let directory = archiveURL.deletingLastPathComponent()
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

            let data = try encoder.encode(records)
            try data.write(to: archiveURL, options: [.atomic])
        } catch {
            print("保存记录归档失败: \(error.localizedDescription)")
        }
    }
}

struct MirrorAIResult {
    let transcript: String
    let emotionSummary: String
    let eventSummary: String
    let aiReflection: String
    let memoryTags: [String]
    let memorySentence: String
}

private struct MirrorAIService {
    func process(recording: MirrorAudioRecording, prompt: PromptItem) async throws -> MirrorAIResult {
        let transcript = try await transcribeAudio(at: recording.url)
        let reflection = try await reflect(on: transcript, prompt: prompt)

        return MirrorAIResult(
            transcript: transcript,
            emotionSummary: reflection.emotionSummary,
            eventSummary: reflection.eventSummary,
            aiReflection: reflection.aiReflection,
            memoryTags: reflection.memoryTags,
            memorySentence: reflection.memorySentence
        )
    }

    private func transcribeAudio(at url: URL) async throws -> String {
        let config = try MirrorAIConfig.current()
        var request = URLRequest(url: config.transcriptionsURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")

        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.appendMultipartField(name: "model", value: config.transcriptionModel, boundary: boundary)
        body.appendMultipartFile(name: "file", filename: url.lastPathComponent, mimeType: "audio/mp4", fileURL: url, boundary: boundary)
        body.appendString("--\(boundary)--\r\n")

        let (data, response) = try await URLSession.shared.upload(for: request, from: body)

        do {
            try Self.validate(response: response, data: data)
        } catch {
            return try await transcribeWithAppleSpeech(at: url)
        }

        let transcription = try JSONDecoder().decode(TranscriptionResponse.self, from: data)
        return transcription.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func transcribeWithAppleSpeech(at url: URL) async throws -> String {
        let status = await requestSpeechAuthorization()
        guard status == .authorized else {
            throw MirrorAIError.speechRecognitionDenied
        }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh_CN")) ?? SFSpeechRecognizer(),
              recognizer.isAvailable else {
            throw MirrorAIError.speechRecognitionUnavailable
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = SFSpeechURLRecognitionRequest(url: url)
            request.shouldReportPartialResults = false

            var didResume = false
            recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal, !didResume {
                    didResume = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                    return
                }

                if let error, !didResume {
                    didResume = true
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    private func reflect(on transcript: String, prompt: PromptItem) async throws -> ReflectionResponse {
        let config = try MirrorAIConfig.current()
        var request = URLRequest(url: config.chatCompletionsURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let messages = [
            ChatMessage(
                role: "system",
                content: """
                你是 mirror 里的记录整理助手。你的语气克制、温柔、客观，不替用户下判断，不把用户病理化。只输出 JSON，字段必须是 emotionSummary、eventSummary、aiReflection、memoryTags、memorySentence。
                """
            ),
            ChatMessage(
                role: "user",
                content: """
                当时的问题：\(prompt.primaryText)
                追问：\(prompt.followUpText)

                用户录音转写：
                \(transcript)

                请整理成：
                emotionSummary：1-3 句，描述可能的情绪和身体感受，用“不确定但可观察”的语气。
                eventSummary：1-3 句，只整理发生了什么、用户在意什么。
                aiReflection：一小段给用户看的回应，像一个清醒的朋友，承认感受，帮他把事情放回可处理的位置，不说教。
                memoryTags：4-7 个短词，适合未来回看和聚合。优先包含情绪、事件、关系、主题、需求，例如“疲惫”“工作沟通”“边界感”“被看见”“休息”。每个词不超过 6 个汉字。
                memorySentence：一句未来回看时能重新进入这段记录的话，像书签，不诊断，不下结论。
                """
            )
        ]

        let payload = ChatRequest(model: config.chatModel, messages: messages, temperature: 0.4)
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.validate(response: response, data: data)

        let chat = try JSONDecoder().decode(ChatResponse.self, from: data)
        guard let content = chat.choices.first?.message.content else {
            throw MirrorAIError.emptyResponse
        }

        return try Self.decodeReflection(from: content)
    }

    private static func validate(response: URLResponse, data: Data) throws {
        guard let httpResponse = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
            throw MirrorAIError.requestFailed(message)
        }
    }

    private static func decodeReflection(from content: String) throws -> ReflectionResponse {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)

        if let data = trimmed.data(using: .utf8),
           let response = try? JSONDecoder().decode(ReflectionResponse.self, from: data) {
            return response
        }

        guard
            let start = trimmed.firstIndex(of: "{"),
            let end = trimmed.lastIndex(of: "}")
        else {
            throw MirrorAIError.invalidResponse
        }

        let json = String(trimmed[start...end])
        guard let data = json.data(using: .utf8) else {
            throw MirrorAIError.invalidResponse
        }

        return try JSONDecoder().decode(ReflectionResponse.self, from: data)
    }
}

private struct MirrorAIConfig {
    let apiKey: String
    let chatCompletionsURL: URL
    let chatModel: String
    let transcriptionsURL: URL
    let transcriptionModel: String

    static func current() throws -> MirrorAIConfig {
        let info = Bundle.main.infoDictionary ?? [:]
        let apiKey = try stringValue(named: "OpenAIAPIKey", in: info)
        let chatURLString = try stringValue(named: "OpenAIChatCompletionsURL", in: info)
        let chatModel = try stringValue(named: "OpenAIChatModel", in: info)
        let transcriptionURLString = try stringValue(named: "OpenAITranscriptionsURL", in: info)
        let transcriptionModel = try stringValue(named: "OpenAITranscriptionModel", in: info)

        guard let chatURL = URL(string: chatURLString),
              let transcriptionURL = URL(string: transcriptionURLString) else {
            throw MirrorAIError.missingConfiguration
        }

        return MirrorAIConfig(
            apiKey: apiKey,
            chatCompletionsURL: chatURL,
            chatModel: chatModel,
            transcriptionsURL: transcriptionURL,
            transcriptionModel: transcriptionModel
        )
    }

    private static func stringValue(named name: String, in info: [String: Any]) throws -> String {
        guard let value = info[name] as? String,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !value.hasPrefix("$(") else {
            throw MirrorAIError.missingConfiguration
        }

        return value
    }
}

private enum MirrorAIError: LocalizedError {
    case missingConfiguration
    case emptyResponse
    case invalidResponse
    case speechRecognitionDenied
    case speechRecognitionUnavailable
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            return "AI 配置不完整。"
        case .emptyResponse:
            return "AI 没有返回内容。"
        case .invalidResponse:
            return "AI 返回格式无法解析。"
        case .speechRecognitionDenied:
            return "语音识别权限没有开启。"
        case .speechRecognitionUnavailable:
            return "当前设备暂时不能使用语音识别。"
        case .requestFailed(let message):
            return message
        }
    }
}

private struct TranscriptionResponse: Decodable {
    let text: String
}

private struct ReflectionResponse: Decodable {
    let emotionSummary: String
    let eventSummary: String
    let aiReflection: String
    let memoryTags: [String]
    let memorySentence: String
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
}

private struct ChatMessage: Codable {
    let role: String
    let content: String
}

private struct ChatResponse: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let message: ChatMessage
    }
}

private extension Data {
    mutating func appendMultipartField(name: String, value: String, boundary: String) {
        appendString("--\(boundary)\r\n")
        appendString("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        appendString("\(value)\r\n")
    }

    mutating func appendMultipartFile(name: String, filename: String, mimeType: String, fileURL: URL, boundary: String) {
        appendString("--\(boundary)\r\n")
        appendString("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n")
        appendString("Content-Type: \(mimeType)\r\n\r\n")

        if let fileData = try? Data(contentsOf: fileURL) {
            append(fileData)
        }

        appendString("\r\n")
    }

    mutating func appendString(_ string: String) {
        if let data = string.data(using: .utf8) {
            append(data)
        }
    }
}

@MainActor
final class MirrorAudioRecorder: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var permissionDenied = false

    private var recorder: AVAudioRecorder?
    private var recordingStartDate: Date?

    func startRecording() {
        requestRecordPermission { [weak self] granted in
            guard let self else { return }

            guard granted else {
                permissionDenied = true
                return
            }

            permissionDenied = false
            beginRecording()
        }
    }

    func stopRecording() -> MirrorAudioRecording? {
        guard let recorder else { return nil }

        let duration = max(recorder.currentTime, recordingStartDate.map { Date().timeIntervalSince($0) } ?? 0)
        let url = recorder.url

        recorder.stop()
        self.recorder = nil
        recordingStartDate = nil
        isRecording = false

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        return MirrorAudioRecording(url: url, duration: duration)
    }

    private func beginRecording() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)

            let url = try makeRecordingURL()
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]

            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.prepareToRecord()
            recorder.record()

            self.recorder = recorder
            recordingStartDate = Date()
            isRecording = true
        } catch {
            isRecording = false
            recorder = nil
            recordingStartDate = nil
            print("录音启动失败: \(error.localizedDescription)")
        }
    }

    private func requestRecordPermission(_ completion: @escaping @MainActor (Bool) -> Void) {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            Task { @MainActor in
                completion(granted)
            }
        }
    }

    private func makeRecordingURL() throws -> URL {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Recordings", isDirectory: true)

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let fileName = "mirror-\(Int(Date().timeIntervalSince1970)).m4a"
        return directory.appendingPathComponent(fileName)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
