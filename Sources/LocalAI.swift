import Foundation
import SwiftLlama

@MainActor
final class LocalAI {
    static let shared = LocalAI()

    private var service: LlamaService?
    private var loadedID = ""

    private func loadIfNeeded() -> LlamaService? {
        let store = ModelStore.shared
        guard store.isReady else {
            service = nil
            return nil
        }
        if let service, loadedID == store.selectedID { return service }
        service = nil // free the old model first
        let newService = LlamaService(modelUrl: store.path(store.selected), config: .init(batchSize: 256, maxTokenCount: 4096, useGPU: true))
        service = newService
        loadedID = store.selectedID
        return newService
    }

    private func run(_ system: String, _ user: String, think: Bool) async throws -> String {
        guard let service = loadIfNeeded() else { return "" }
        func safe(_ text: String) -> String { text.replacingOccurrences(of: "<|im_", with: "<| im_") }
        // Built here (ChatML) so thinking can be switched on or off.
        let start: String = "<|im_start|>system\n\(safe(system))<|im_end|>\n"
        let middle: String = "<|im_start|>user\n\(safe(user))<|im_end|>\n"
        let thinking: String = think ? "<think>\n" : "<think>\n\n</think>\n\n"
        let prompt: String = "\(start)\(middle)<|im_start|>assistant\n\(thinking)"
        let stream = try await service.streamCompletion(of: [LlamaChatMessage(role: .user, content: prompt)],
                                                        samplingConfig: .init(temperature: think ? 0.6 : 0.1, seed: 42))
        var result = ""
        for try await token in stream { result += token }
        if think {
            // Unfinished thinking means no answer yet.
            guard let end = result.range(of: "</think>") else { return "" }
            result = String(result[end.upperBound...])
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One reply. Uses thinking if "Think harder" is on, and falls back if it runs out of room.
    func complete(system: String, user: String, allowThink: Bool = true) async -> String? {
        if allowThink, UserDefaults.standard.bool(forKey: "sahand_info_think_harder"),
           let thought = try? await run(system, user, think: true), !thought.isEmpty {
            return thought
        }
        guard let plain = try? await run(system, user, think: false), !plain.isEmpty else { return nil }
        return plain
    }

    func answer(question: String, relevantNotes: [Note]) async -> String {
        guard ModelStore.shared.isReady else { return "Download a model first in Settings, under Offline Model." }
        return await complete(system: AIProtocol.systemPrompt(notes: relevantNotes), user: question)
            ?? "The local AI couldn't answer. Try a shorter request or a smaller model."
    }
}
