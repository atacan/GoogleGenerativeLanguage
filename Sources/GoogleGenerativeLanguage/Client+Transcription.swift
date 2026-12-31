import GoogleGenerativeLanguageTypes

extension Client {
    /// Transcribes an uploaded audio file using the beta Interactions API.
    ///
    /// Configure the client with Google's global endpoint. The returned resource
    /// retains word timestamps, speaker labels, detected language codes, usage,
    /// and all generated steps. Pass `background: true` for long recordings and
    /// poll completion with `getInteraction`.
    public func transcribeAudio(
        fileURI: String,
        mimeType: Components.Schemas.InteractionsAudioContent.MimeTypePayload = .audioMpeg,
        configuration: Components.Schemas.InteractionsTranscriptionConfig? = nil,
        model: String = "gemini-transcribe-1",
        background: Bool? = nil,
        store: Bool? = nil
    ) async throws -> Components.Schemas.InteractionsInteraction {
        let response = try await createInteraction(
            path: .init(apiVersion: "v1beta"),
            headers: .init(accept: [.init(contentType: .json)]),
            body: .json(
                .InteractionsCreateModelInteractionParams(
                    .init(
                        background: background,
                        generationConfig: configuration.map { .init(transcriptionConfig: $0) },
                        input: .case3([.InteractionsAudioContent(.init(mimeType: mimeType, _type: .audio, uri: fileURI))]),
                        model: model,
                        store: store,
                        stream: false
                    )
                )
            )
        )
        return try response.ok.body.json
    }
}
