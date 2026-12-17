import Foundation
import llama

public enum QwenCleanerError: Error, Sendable {
    case modelLoadFailed(String)
    case contextInitFailed
    case decodeFailed(Int32)
}

private let llamaBackendOnce: Void = {
    if ProcessInfo.processInfo.environment["AKOUO_LLAMA_VERBOSE"] == nil {
        llama_log_set({ _, _, _ in }, nil)
    }
    llama_backend_init()
}()

/// Owns the non-Sendable llama.cpp C handles so actor deinit doesn't touch them directly.
/// Only accessed from inside `QwenCleaner`'s actor isolation.
private final class LlamaState: @unchecked Sendable {
    let model: OpaquePointer
    let vocab: OpaquePointer
    let ctx: OpaquePointer
    let sampler: UnsafeMutablePointer<llama_sampler>
    let batch: OpaquePointer

    init(
        model: OpaquePointer,
        vocab: OpaquePointer,
        ctx: OpaquePointer,
        sampler: UnsafeMutablePointer<llama_sampler>,
        batch: OpaquePointer
    ) {
        self.model = model
        self.vocab = vocab
        self.ctx = ctx
        self.sampler = sampler
        self.batch = batch
    }

    deinit {
        llama_batch_ext_free(batch)
        llama_sampler_free(sampler)
        llama_free(ctx)
        llama_model_free(model)
    }
}

public actor QwenCleaner: Cleaner, TextRewriting {
    private let state: LlamaState
    private let nCtx: Int32
    private let nBatch: Int32
    private let prefixTokens: [llama_token]
    private let suffixTokens: [llama_token]
    private let maxTokensOverride: Int?
    private var prefixWarmed = false

    public init(modelURL: URL, manifest: ModelManifest) throws {
        try self.init(modelURL: modelURL, manifest: manifest, maxTokensOverride: nil)
    }

    internal init(modelURL: URL, manifest: ModelManifest, maxTokensOverride: Int?) throws {
        _ = llamaBackendOnce
        try manifest.validate(modelFile: modelURL)

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = -1

        guard let loadedModel = llama_model_load_from_file(modelURL.path, modelParams) else {
            throw QwenCleanerError.modelLoadFailed(modelURL.path)
        }
        guard let loadedVocab = llama_model_get_vocab(loadedModel) else {
            llama_model_free(loadedModel)
            throw QwenCleanerError.modelLoadFailed("Failed to read vocab from \(modelURL.path)")
        }

        let contextSize: Int32 = 1024
        let batchSize: Int32 = 512
        var ctxParams = llama_context_default_params()
        ctxParams.n_ctx = UInt32(contextSize)
        ctxParams.n_batch = UInt32(batchSize)
        ctxParams.n_ubatch = UInt32(batchSize)
        ctxParams.offload_kqv = true
        ctxParams.op_offload = true
        let threads = Int32(max(1, min(4, ProcessInfo.processInfo.activeProcessorCount)))
        ctxParams.n_threads = threads
        ctxParams.n_threads_batch = threads

        guard let loadedCtx = llama_init_from_model(loadedModel, ctxParams) else {
            llama_model_free(loadedModel)
            throw QwenCleanerError.contextInitFailed
        }

        guard let loadedSampler = llama_sampler_init_greedy() else {
            llama_free(loadedCtx)
            llama_model_free(loadedModel)
            throw QwenCleanerError.contextInitFailed
        }

        guard let loadedBatch = llama_batch_ext_init(loadedCtx) else {
            llama_sampler_free(loadedSampler)
            llama_free(loadedCtx)
            llama_model_free(loadedModel)
            throw QwenCleanerError.contextInitFailed
        }

        self.state = LlamaState(
            model: loadedModel,
            vocab: loadedVocab,
            ctx: loadedCtx,
            sampler: loadedSampler,
            batch: loadedBatch
        )
        self.nCtx = contextSize
        self.nBatch = batchSize
        self.maxTokensOverride = maxTokensOverride

        let prompt = CleanupPrompt.bundled.system
        let prefixText = "<|im_start|>system\n\(prompt)<|im_end|>\n<|im_start|>user\n"
        let suffixText = "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
        self.prefixTokens = Self.tokenize(prefixText, vocab: loadedVocab, parseSpecial: true)
        self.suffixTokens = Self.tokenize(suffixText, vocab: loadedVocab, parseSpecial: true)
    }

    public func warmUp() async {
        _ = ensurePrefixDecoded()
    }

    public func clean(_ text: String) async -> String {
        guard CleanupGate.needsModel(text) else { return text }
        guard let formatted = formatSync(text) else { return text }
        guard Guard.check(input: text, output: formatted) else { return text }
        return formatted
    }

    public func format(_ text: String) async -> String? {
        formatSync(text)
    }

    public func rewrite(selection: String, instruction: String) async -> String? {
        let trimmedSelection = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedInstruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSelection.isEmpty, !trimmedInstruction.isEmpty else { return nil }

        // Clear KV cache and invalidate the dictation prefix so normal dictation re-warms cleanly afterward.
        prefixWarmed = false
        if let mem = llama_get_memory(state.ctx) {
            _ = llama_memory_seq_rm(mem, 0, -1, -1)
        }

        let sys = "Rewrite the given text according to the user's instruction. Output ONLY the rewritten text, with no explanation, markdown fences, or surrounding quotes."
        let promptText = "<|im_start|>system\n\(sys)<|im_end|>\n<|im_start|>user\nInstruction: \(trimmedInstruction)\n\nText:\n\(trimmedSelection)<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
        let promptTokens = Self.tokenize(promptText, vocab: state.vocab, parseSpecial: true)
        guard promptTokens.count < Int(nCtx) - 16 else { return nil }

        let selectionTokens = Self.tokenize(trimmedSelection, vocab: state.vocab, parseSpecial: false)
        let maxNew = max(16, min(Int(Double(selectionTokens.count) * 1.8) + 64, Int(nCtx) - promptTokens.count))

        guard decodeChunked(promptTokens, startPos: 0, requestLastLogits: true) else {
            return nil
        }

        var pos = Int32(promptTokens.count)
        var outputBytes: [UInt8] = []
        outputBytes.reserveCapacity(trimmedSelection.utf8.count + 64)
        var stopped = false

        for _ in 0..<maxNew {
            let token = llama_sampler_sample(state.sampler, state.ctx, -1)
            if llama_vocab_is_eog(state.vocab, token) {
                stopped = true
                break
            }
            appendPiece(token, to: &outputBytes)

            llama_batch_ext_clear(state.batch)
            let idx = llama_batch_ext_add_token(state.batch, 0, token)
            guard idx >= 0 else { return nil }
            var p = llama_pos(pos)
            llama_batch_ext_set_pos(state.batch, idx, &p)
            llama_batch_ext_set_output_logits(state.batch, idx, true)
            let status = llama_process(state.ctx, LLAMA_PROCESS_TYPE_DECODE, state.batch)
            guard status == 0 else { return nil }
            pos += 1
        }

        guard stopped else { return nil }
        let out = String(decoding: outputBytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return out.isEmpty ? nil : out
    }

    private func ensurePrefixDecoded() -> Bool {
        if prefixWarmed { return true }
        if let mem = llama_get_memory(state.ctx) {
            _ = llama_memory_seq_rm(mem, 0, -1, -1)
        }
        guard decodeChunked(prefixTokens, startPos: 0, requestLastLogits: false) else {
            return false
        }
        prefixWarmed = true
        return true
    }

    private func formatSync(_ text: String) -> String? {
        guard ensurePrefixDecoded() else { return nil }
        if let mem = llama_get_memory(state.ctx) {
            _ = llama_memory_seq_rm(mem, 0, llama_pos(prefixTokens.count), -1)
        }

        let userTokens = Self.tokenize(text, vocab: state.vocab, parseSpecial: false)
        let tailTokens = userTokens + suffixTokens
        let promptLen = prefixTokens.count + tailTokens.count
        guard promptLen < Int(nCtx) else { return nil }

        let defaultMaxNew = Int(Double(userTokens.count) * 1.5) + 16
        let maxNew = max(1, min(maxTokensOverride ?? defaultMaxNew, Int(nCtx) - promptLen))

        guard decodeChunked(tailTokens, startPos: Int32(prefixTokens.count), requestLastLogits: true) else {
            return nil
        }

        var pos = Int32(promptLen)
        var outputBytes: [UInt8] = []
        outputBytes.reserveCapacity(text.utf8.count + 32)
        var stopped = false

        for _ in 0..<maxNew {
            let token = llama_sampler_sample(state.sampler, state.ctx, -1)
            if llama_vocab_is_eog(state.vocab, token) {
                stopped = true
                break
            }
            appendPiece(token, to: &outputBytes)

            llama_batch_ext_clear(state.batch)
            let idx = llama_batch_ext_add_token(state.batch, 0, token)
            guard idx >= 0 else { return nil }
            var p = llama_pos(pos)
            llama_batch_ext_set_pos(state.batch, idx, &p)
            llama_batch_ext_set_output_logits(state.batch, idx, true)
            let status = llama_process(state.ctx, LLAMA_PROCESS_TYPE_DECODE, state.batch)
            guard status == 0 else { return nil }
            pos += 1
        }

        guard stopped else { return nil }
        return String(decoding: outputBytes, as: UTF8.self)
    }

    private func decodeChunked(_ tokens: [llama_token], startPos: Int32, requestLastLogits: Bool) -> Bool {
        if tokens.isEmpty { return true }
        var offset = 0
        var pos = startPos
        let step = Int(nBatch)
        while offset < tokens.count {
            let end = min(offset + step, tokens.count)
            llama_batch_ext_clear(state.batch)
            var lastIdx: Int32 = -1
            for i in offset..<end {
                let idx = llama_batch_ext_add_token(state.batch, 0, tokens[i])
                guard idx >= 0 else { return false }
                var p = llama_pos(pos)
                llama_batch_ext_set_pos(state.batch, idx, &p)
                pos += 1
                lastIdx = idx
            }
            if requestLastLogits && end == tokens.count && lastIdx >= 0 {
                llama_batch_ext_set_output_logits(state.batch, lastIdx, true)
            }
            let status = llama_process(state.ctx, LLAMA_PROCESS_TYPE_DECODE, state.batch)
            if status != 0 { return false }
            offset = end
        }
        return true
    }

    private func appendPiece(_ token: llama_token, to buffer: inout [UInt8]) {
        var stackBuf = [CChar](repeating: 0, count: 64)
        let n = llama_token_to_piece(state.vocab, token, &stackBuf, Int32(stackBuf.count), 0, false)
        if n >= 0 {
            for i in 0..<Int(n) {
                buffer.append(UInt8(bitPattern: stackBuf[i]))
            }
        } else {
            let needed = Int(-n)
            var heapBuf = [CChar](repeating: 0, count: needed)
            let m = llama_token_to_piece(state.vocab, token, &heapBuf, Int32(heapBuf.count), 0, false)
            if m > 0 {
                for i in 0..<Int(m) {
                    buffer.append(UInt8(bitPattern: heapBuf[i]))
                }
            }
        }
    }

    private static func tokenize(_ text: String, vocab: OpaquePointer, parseSpecial: Bool) -> [llama_token] {
        let utf8 = Array(text.utf8)
        let byteCount = Int32(utf8.count)
        let capacity = max(16, utf8.count + 16)
        var tokens = [llama_token](repeating: 0, count: capacity)
        let count = utf8.withUnsafeBytes { rawBuf -> Int32 in
            let ptr = rawBuf.bindMemory(to: CChar.self).baseAddress
            return llama_tokenize(vocab, ptr, byteCount, &tokens, Int32(capacity), false, parseSpecial)
        }
        if count >= 0 {
            return Array(tokens.prefix(Int(count)))
        }
        let needed = Int(-count)
        var resized = [llama_token](repeating: 0, count: needed)
        let count2 = utf8.withUnsafeBytes { rawBuf -> Int32 in
            let ptr = rawBuf.bindMemory(to: CChar.self).baseAddress
            return llama_tokenize(vocab, ptr, byteCount, &resized, Int32(needed), false, parseSpecial)
        }
        return count2 > 0 ? Array(resized.prefix(Int(count2))) : []
    }
}
