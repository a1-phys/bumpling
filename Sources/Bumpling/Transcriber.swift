import AVFoundation
import Speech

/// Turns audio into text on this Mac, using the words on screen as hints.
final class Transcriber {
    private static let leadIn: TimeInterval = 0.5
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private let reading: Task<String, Error>
    private var converter: AVAudioConverter?

    init(hints: [String], onText: @escaping @Sendable (String) -> Void) async throws {
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: .current) else {
            throw Failure("Speech recognition doesn't support your language yet.")
        }
        let module = DictationTranscriber(locale: locale, preset: .progressiveShortDictation)
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await download.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw Failure("Speech recognition isn't available right now.")
        }
        self.format = format

        analyzer = SpeechAnalyzer(modules: [module])
        let context = AnalysisContext()
        context.contextualStrings[.general] = hints
        try await analyzer.setContext(context)

        reading = Task {
            var settled = ""
            for try await result in module.results {
                let text = String(result.text.characters)
                if result.isFinal { settled += text }
                onText(result.isFinal ? settled : settled + text)
            }
            return settled.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
        self.input = input
        try await analyzer.start(inputSequence: stream)
        addSilence()
    }

    /// Without a quiet lead-in, the first word is often misheard.
    private func addSilence() {
        let frames = AVAudioFrameCount(format.sampleRate * Self.leadIn)
        guard let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }
        silence.frameLength = frames
        for buffer in UnsafeMutableAudioBufferListPointer(silence.mutableAudioBufferList) {
            memset(buffer.mData, 0, Int(buffer.mDataByteSize))
        }
        input.yield(AnalyzerInput(buffer: silence))
    }

    func add(_ buffer: AVAudioPCMBuffer) throws {
        input.yield(AnalyzerInput(buffer: try convert(buffer)))
    }

    func finish() async throws -> String {
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await reading.value
    }

    func cancel() async {
        input.finish()
        reading.cancel()
        await analyzer.cancelAndFinishNow()
    }

    private func convert(_ buffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        if buffer.format == format { return buffer }
        if converter == nil {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            throw Failure("The microphone's audio format isn't supported.")
        }
        var given = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        if let error { throw error }
        return output
    }
}

/// Records from the microphone while the talk key is held. Used once per request.
actor Listener {
    /// People let go of the key slightly before they finish speaking.
    private static let extraTime: Duration = .milliseconds(300)

    private let engine = AVAudioEngine()
    private var transcriber: Transcriber?
    private var feed: AsyncStream<AVAudioPCMBuffer>.Continuation?
    private var feeding: Task<Void, Error>?
    private var isCancelled = false

    static var isAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    /// Records straight away, so words said while the hints and speech recognition load aren't lost.
    func start(
        hints: @Sendable () async -> [String], onText: @escaping @Sendable (String) -> Void,
        onLevel: @escaping @Sendable (Float) -> Void
    ) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw Failure("Bumpling can't hear you. Turn on the microphone for Bumpling in System Settings.")
        }
        guard !isCancelled else { throw CancellationError() }
        let buffers = try startRecording(onLevel: onLevel)

        let transcriber = try await Transcriber(hints: hints(), onText: onText)
        guard !isCancelled else {
            await transcriber.cancel()
            throw CancellationError()
        }
        self.transcriber = transcriber
        feeding = Task { for await buffer in buffers { try transcriber.add(buffer) } }
    }

    func finish() async throws -> String {
        try await Task.sleep(for: Self.extraTime)
        stopRecording()
        try await feeding?.value
        guard let transcriber else { return "" }
        return try await transcriber.finish()
    }

    func cancel() async {
        isCancelled = true
        stopRecording()
        feeding?.cancel()
        await transcriber?.cancel()
    }

    private func startRecording(onLevel: @escaping @Sendable (Float) -> Void) throws -> AsyncStream<AVAudioPCMBuffer> {
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw Failure("I can't find a microphone.") }
        let (buffers, feed) = AsyncStream<AVAudioPCMBuffer>.makeStream()
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            feed.yield(buffer)
            onLevel(Self.level(of: buffer))
        }
        self.feed = feed
        try engine.start()
        return buffers
    }

    private func stopRecording() {
        guard let feed else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        feed.finish()
        self.feed = nil
    }

    /// Loudness from 0 to 1.
    private static func level(of buffer: AVAudioPCMBuffer) -> Float {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        let power = (0..<count).reduce(Float(0)) { $0 + samples[$1] * samples[$1] } / Float(count)
        return min(1, max(0, (10 * log10(power + 1e-9) + 50) / 40))
    }
}
