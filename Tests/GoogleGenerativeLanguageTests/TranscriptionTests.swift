import Foundation
import GoogleGenerativeLanguage
import GoogleGenerativeLanguageTypes
import HTTPTypes
import OpenAPIRuntime
import Testing

private let transcriptionResponse = #"""
    {
      "id": "interactions/example", "status": "completed", "model": "gemini-transcribe-1",
      "created": "2026-10-31T12:00:00Z", "updated": "2026-10-31T12:00:01Z",
      "steps": [
        {"type":"user_input","content":[{"type":"audio","uri":"https://example.com/audio"}]},
        {"type":"model_output","content":[{"type":"text","text":"Hello world","annotations":[
          {"type":"word_info","text":"Hello","speaker":"spk_1","language_code":"en","start_offset":"0.100s","end_offset":"0.400s"},
          {"type":"word_info","text":"world","speaker":"spk_1","language_code":"en","start_offset":"0.500s","end_offset":"0.800s"}
        ]}]},
        {"type":"model_output","content":[{"type":"text","text":"!"}]}
      ]
    }
    """#

private struct TranscriptionTransport: ClientTransport {
    var check: @Sendable (HTTPRequest, HTTPBody?) async throws -> Void = { _, _ in }
    var response: String = transcriptionResponse
    var contentType: String = "application/json"
    var status: HTTPResponse.Status = .ok

    func send(_ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String) async throws -> (HTTPResponse, HTTPBody?) {
        #expect(operationID == "CreateInteraction")
        try await check(request, body)
        return (HTTPResponse(status: status, headerFields: [.contentType: contentType]), HTTPBody(response))
    }
}

private func requestJSON(_ body: HTTPBody?) async throws -> [String: Any] {
    let data = try await Data(collecting: #require(body), upTo: 100_000)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

struct TranscriptionTests {
    private let serverURL = URL(string: "https://generativelanguage.googleapis.com")!

    @Test func nonStoredTranscriptionDecodesWithoutAnInteractionID() async throws {
        let transport = TranscriptionTransport(
            response: transcriptionResponse.replacingOccurrences(of: #""id": "interactions/example", "#, with: "")
        )
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test-key"))
        let response = try await client.createInteraction(
            path: .init(apiVersion: "v1beta"),
            body: .json(
                .InteractionsCreateModelInteractionParams(
                    .init(input: .case3([.InteractionsAudioContent(.init(_type: .audio, uri: "https://example.com/audio"))]), model: "gemini-3.5-transcribe", store: false)
                )
            )
        )
        let interaction = try response.ok.body.json
        #expect(interaction.id == nil)
        #expect(interaction.status == .completed)
        #expect(interaction.outputText == "Hello world!")
        #expect(interaction.wordAnnotations.count == 2)
    }

    @Test func liveFailureDiagnosticsReportDecodingPathWithoutRequestSecrets() {
        let secret = "sensitive-api-key-and-audio"
        let error = ClientError(
            operationID: "CreateInteraction",
            operationInput: secret,
            request: HTTPRequest(method: .post, scheme: "https", authority: "example.com", path: "/v1beta/interactions", headerFields: [HTTPField.Name("x-goog-api-key")!: secret]),
            requestBody: HTTPBody(secret),
            response: HTTPResponse(status: .ok),
            causeDescription: secret,
            underlyingError: DecodingError.keyNotFound(
                TranscriptionDiagnosticKey.id,
                .init(codingPath: [], debugDescription: secret)
            )
        )
        let diagnostic = transcriptionLiveFailureDescription(error)
        #expect(diagnostic.contains("HTTP 200"))
        #expect(diagnostic.contains("missing required key 'id' at $"))
        #expect(!diagnostic.contains(secret))
        #expect(!diagnostic.contains("x-goog-api-key"))
    }

    @Test func transcriptionUsesBetaRouteAndAPIKeyWithSmartConfiguration() async throws {
        let transport = TranscriptionTransport(check: { request, body in
            #expect(request.method == .post)
            #expect(request.path == "/v1beta/interactions")
            #expect(request.headerFields[HTTPField.Name("x-goog-api-key")!] == "test-key")
            #expect(request.headerFields[.authorization] == nil)
            #expect(request.headerFields[.accept] == "application/json")
            let json = try await requestJSON(body)
            #expect(json["model"] as? String == "gemini-transcribe-1")
            #expect(json["stream"] as? Bool == false)
            let input = try #require(json["input"] as? [[String: Any]])
            #expect(input.first?["type"] as? String == "audio")
            #expect(input.first?["uri"] as? String == "https://example.com/audio")
            #expect(input.first?["mime_type"] as? String == "audio/mp3")
            let generation = try #require(json["generation_config"] as? [String: Any])
            let config = try #require(generation["transcription_config"] as? [String: Any])
            #expect(config["language_codes"] as? [String] == ["en-US"])
            #expect(config["custom_vocabulary"] as? [String] == ["Swift"])
            #expect(config["mode"] as? String == "smart")
        })
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test-key"))
        let result = try await client.transcribeAudio(
            fileURI: "https://example.com/audio",
            mimeType: .audioMp3,
            configuration: .init(customVocabulary: ["Swift"], languageCodes: ["en-US"], mode: .case2(.smart))
        )
        #expect(result.outputText == "Hello world!")
        #expect(result.wordAnnotations.map(\.text) == ["Hello", "world"])
        #expect(result.wordAnnotations.first?.speaker == "spk_1")
        #expect(result.wordAnnotations.first?.languageCode == "en")
        #expect(result.wordAnnotations.first?.startOffset == "0.100s")
        #expect(result.wordAnnotations.last?.endOffset == "0.800s")
    }

    @Test func smartModeSupportsSourceTextAndBackgroundOptions() async throws {
        let transport = TranscriptionTransport(check: { _, body in
            let json = try await requestJSON(body)
            #expect(json["model"] as? String == "gemini-transcribe-1")
            #expect(json["background"] as? Bool == true)
            #expect(json["store"] as? Bool == true)
            let generation = try #require(json["generation_config"] as? [String: Any])
            let config = try #require(generation["transcription_config"] as? [String: Any])
            let mode = try #require(config["mode"] as? [String: Any])
            #expect(mode["type"] as? String == "smart")
            #expect(mode["source_text"] as? String == "Original draft text.")
        })
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test"))
        _ = try await client.transcribeAudio(
            fileURI: "https://example.com/audio",
            configuration: .init(
                mode: .InteractionsTranscriptionMode(
                    .InteractionsSmartTranscriptionMode(
                        .init(sourceText: "Original draft text.", _type: .smart)
                    )
                )
            ),
            background: true,
            store: true
        )
    }

    @Test func generateContentSupportsGeminiTranscribe1ConfigAndOutput() async throws {
        let generateResponse = #"""
            {
              "candidates": [
                {
                  "content": {
                    "role": "model",
                    "parts": [
                      {
                        "audioTranscription": {
                          "text": "Hello world",
                          "languageCode": "en",
                          "speakerLabel": "spk_1",
                          "words": [
                            {"word": "Hello", "startOffset": "0.100s", "endOffset": "0.400s"},
                            {"word": "world", "startOffset": "0.500s", "endOffset": "0.800s"}
                          ]
                        }
                      }
                    ]
                  }
                }
              ]
            }
            """#
        let transport = GenerateContentTranscriptionTransport(
            check: { request, body in
                #expect(request.path == "/v1beta/models/gemini-transcribe-1:generateContent")
                let json = try await requestJSON(body)
                let generationConfig = try #require(json["generationConfig"] as? [String: Any])
                let transcriptionConfig = try #require(generationConfig["audioTranscriptionConfig"] as? [String: Any])
                #expect(transcriptionConfig["mode"] as? String == "VERBATIM")
                #expect(transcriptionConfig["diarization"] as? Bool == true)
                #expect(transcriptionConfig["wordTimestamp"] as? Bool == true)
                #expect(transcriptionConfig["customVocabulary"] as? [String] == ["Gemini"])
                #expect(transcriptionConfig["languageCodes"] as? [String] == ["en-US"])
            },
            response: generateResponse
        )
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test"))
        let response = try await client.generateContent(
            path: .init(model: "gemini-transcribe-1"),
            body: .json(
                .init(
                    contents: [
                        .init(
                            parts: [.init(fileData: .init(value1: .init(fileUri: "https://example.com/audio", mimeType: "audio/mpeg")))],
                            role: .user
                        )
                    ],
                    generationConfig: .init(
                        value1: .init(
                            audioTranscriptionConfig: .init(
                                value1: .init(
                                    customVocabulary: ["Gemini"],
                                    diarization: true,
                                    languageCodes: ["en-US"],
                                    mode: .verbatim,
                                    wordTimestamp: true
                                )
                            )
                        )
                    ),
                    model: "gemini-transcribe-1"
                )
            )
        )
        let transcription = try #require(response.default.body.json.candidates?.first?.content?.value1.parts?.first?.audioTranscription?.value1)
        #expect(transcription.text == "Hello world")
        #expect(transcription.languageCode == "en")
        #expect(transcription.speakerLabel == "spk_1")
        #expect(transcription.words?.map(\.word) == ["Hello", "world"])
    }

    @Test func liveTranscriptionBidiWireModelsRoundTrip() throws {
        let setupMessage = Components.Schemas.BidiGenerateContentClientMessage(
            setup: .init(
                value1: .init(
                    inputAudioTranscription: .init(
                        value1: .init(
                            customVocabulary: ["Swift", "Gemini"],
                            languageCodes: ["en-US"]
                        )
                    ),
                    model: "models/gemini-transcribe-live-1"
                )
            )
        )
        let encodedSetup = try JSONEncoder().encode(setupMessage)
        let setupJSON = try #require(JSONSerialization.jsonObject(with: encodedSetup) as? [String: Any])
        let setup = try #require(setupJSON["setup"] as? [String: Any])
        #expect(setup["model"] as? String == "models/gemini-transcribe-live-1")
        let inputConfig = try #require(setup["inputAudioTranscription"] as? [String: Any])
        #expect(inputConfig["customVocabulary"] as? [String] == ["Swift", "Gemini"])

        let serverPayload = #"""
            {
              "serverContent": {
                "interimInputTranscription": {"text": "Hel", "languageCode": "en"},
                "inputTranscription": {"text": "Hello world", "languageCode": "en", "startOffset": "0.100s", "endOffset": "0.800s"}
              }
            }
            """#
        let serverMessage = try JSONDecoder().decode(Components.Schemas.BidiGenerateContentServerMessage.self, from: Data(serverPayload.utf8))
        #expect(serverMessage.serverContent?.value1.interimInputTranscription?.value1.text == "Hel")
        #expect(serverMessage.serverContent?.value1.inputTranscription?.value1.text == "Hello world")
        #expect(serverMessage.serverContent?.value1.inputTranscription?.value1.languageCode == "en")
    }

    @Test func verbatimSupportsDiarizationAndWordTimestamps() async throws {
        let transport = TranscriptionTransport(check: { _, body in
            let json = try await requestJSON(body)
            let generation = try #require(json["generation_config"] as? [String: Any])
            let config = try #require(generation["transcription_config"] as? [String: Any])
            let mode = try #require(config["mode"] as? [String: Any])
            #expect(mode["type"] as? String == "verbatim")
            #expect(mode["diarization_mode"] as? String == "speaker")
            #expect(mode["timestamp_granularities"] as? [String] == ["word"])
        })
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test"))
        _ = try await client.transcribeAudio(
            fileURI: "https://example.com/audio",
            configuration: .init(
                mode: .InteractionsTranscriptionMode(
                    .InteractionsVerbatimTranscriptionMode(
                        .init(
                            diarizationMode: "speaker",
                            timestampGranularities: ["word"],
                            _type: .verbatim
                        )
                    )
                )
            )
        )
    }

    @Test func bearerCredentialsAndFutureModelStringsAreSupported() async throws {
        let transport = TranscriptionTransport(
            check: { request, body in
                #expect(request.headerFields[.authorization] == "Bearer test-token")
                #expect(request.headerFields[HTTPField.Name("x-goog-api-key")!] == nil)
                let json = try await requestJSON(body)
                #expect(json["model"] as? String == "future-transcription-model")
            },
            response: transcriptionResponse.replacingOccurrences(of: "gemini-transcribe-1", with: "future-transcription-model")
        )
        let client = Client(serverURL: serverURL, transport: transport, authentication: .bearer("test-token"))
        let result = try await client.transcribeAudio(fileURI: "https://example.com/audio", model: "future-transcription-model")
        #expect(result.model == "future-transcription-model")
    }

    @Test func missingCredentialsFailBeforeSendingTranscription() async throws {
        let transport = TranscriptionTransport(check: { _, _ in Issue.record("Request reached transport without credentials") })
        let client = Client(serverURL: serverURL, transport: transport, authentication: .none)
        do {
            _ = try await client.transcribeAudio(fileURI: "https://example.com/audio")
            Issue.record("Expected authentication failure")
        } catch {
            #expect(String(describing: error).contains("unsatisfiedSecurityRequirements"))
        }
    }

    @Test func typedTagsPreserveStepsAndAnnotationsOnRoundTrip() throws {
        let interaction = try JSONDecoder().decode(Components.Schemas.InteractionsInteraction.self, from: Data(transcriptionResponse.utf8))
        guard case .InteractionsModelOutputStep(let output) = interaction.steps[1],
            case .InteractionsTextContent(let text) = output.content?.first,
            case .InteractionsWordInfo(let word) = text.annotations?.first
        else {
            Issue.record("Incorrect union branch decoded")
            return
        }
        #expect(word.text == "Hello")
        let encoded = try JSONEncoder().encode(interaction)
        let decoded = try JSONDecoder().decode(Components.Schemas.InteractionsInteraction.self, from: encoded)
        #expect(decoded.outputText == interaction.outputText)
        #expect(decoded.wordAnnotations == interaction.wordAnnotations)
    }

    @Test func lowLevelInteractionsSupportsSSE() async throws {
        let transport = TranscriptionTransport(
            check: { _, body in
                let json = try await requestJSON(body)
                #expect(json["stream"] as? Bool == true)
            },
            response:
                "event: interaction.completed\ndata: {\"event_type\":\"interaction.completed\",\"interaction\":{\"id\":\"example\",\"model\":\"gemini-3.5-transcribe\",\"status\":\"completed\"}}\n\n",
            contentType: "text/event-stream"
        )
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test"))
        let response = try await client.createInteraction(
            path: .init(apiVersion: "v1beta"),
            body: .json(
                .InteractionsCreateModelInteractionParams(
                    .init(
                        input: .case3([.InteractionsAudioContent(.init(_type: .audio, uri: "https://example.com/audio"))]),
                        model: "gemini-3.5-transcribe",
                        stream: true
                    )
                )
            )
        )
        let events = try response.ok.body.textEventStream.asDecodedServerSentEventsWithJSONData(of: Components.Schemas.InteractionsInteractionSseEvent.self)
        var count = 0
        for try await event in events {
            guard case .InteractionsInteractionCompletedEvent(let completed) = event.data else {
                Issue.record("Expected a completion event")
                continue
            }
            #expect(completed.interaction.id == "example")
            #expect(completed.interaction.model == "gemini-3.5-transcribe")
            count += 1
        }
        #expect(count == 1)
    }

    @Test func lowLevelAPIKeepsTypedErrorResponses() async throws {
        let transport = TranscriptionTransport(response: #"{"error":{"code":"invalid_argument","message":"bad audio"}}"#, status: .badRequest)
        let client = Client(serverURL: serverURL, transport: transport, authentication: .apiKey("test"))
        let response = try await client.createInteraction(
            path: .init(apiVersion: "v1beta"),
            body: .json(.InteractionsCreateModelInteractionParams(.init(input: .case4("test"), model: "gemini-3.5-transcribe")))
        )
        guard case .clientError(let code, let failure) = response else {
            Issue.record("Expected a typed client error")
            return
        }
        #expect(code == 400)
        #expect(try failure.body.json.error.message == "bad audio")
    }
}

private enum TranscriptionDiagnosticKey: String, CodingKey {
    case id
}

private struct GenerateContentTranscriptionTransport: ClientTransport {
    var check: @Sendable (HTTPRequest, HTTPBody?) async throws -> Void
    var response: String

    func send(_ request: HTTPRequest, body: HTTPBody?, baseURL: URL, operationID: String) async throws -> (HTTPResponse, HTTPBody?) {
        #expect(operationID == "GenerateContent")
        try await check(request, body)
        return (HTTPResponse(status: .ok, headerFields: [.contentType: "application/json"]), HTTPBody(response))
    }
}
