# GoogleGenerativeLanguage

[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fatacan%2FGoogleGenerativeLanguage%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/atacan/GoogleGenerativeLanguage)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fatacan%2FGoogleGenerativeLanguage%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/atacan/GoogleGenerativeLanguage)

A community Swift client generated from Google's [Gemini API](https://ai.google.dev/api) v1beta OpenAPI specification. The checked-in specs were refreshed on December 12, 2026; generation uses Swift OpenAPI Generator 1.14.3.

Requires Swift 6.2+ and iOS 16, macOS 13, watchOS 9, tvOS 16, or visionOS 1. Linux is also supported by the package dependencies; this regeneration was verified on macOS.

## Products & Package Traits

| Product | Contents |
| --- | --- |
| `GoogleGenerativeLanguageTypes` | Generated models, operation inputs/outputs, `Servers`, and API protocol |
| `GoogleGenerativeLanguage` | Generated client, shared authentication, helpers, and trait-gated transport factories |

| Trait | Default | Contents |
| --- | --- | --- |
| `URLSession` | Yes | `Client.urlSession(...)` via `swift-openapi-urlsession` (no SwiftNIO dependency) |
| `AsyncHTTPClient` | No | `Client.asyncHTTPClient(...)` and `createClient(...)` via `swift-openapi-async-http-client` (SwiftNIO) |

## Installation

Add the package dependency, then the client and types products. By default, only the `URLSession` trait is enabled so Apple platform apps do not fetch or compile SwiftNIO and its transitive dependencies:

```swift
.package(url: "https://github.com/atacan/GoogleGenerativeLanguage", from: "0.1.0")
```

```swift
.product(name: "GoogleGenerativeLanguage", package: "GoogleGenerativeLanguage"),
.product(name: "GoogleGenerativeLanguageTypes", package: "GoogleGenerativeLanguage"),
```

To use `AsyncHTTPClient` (for example on Linux or for server-side streaming), enable the `AsyncHTTPClient` trait in your `Package.swift`:

```swift
// AsyncHTTPClient only (skips swift-openapi-urlsession):
.package(url: "https://github.com/atacan/GoogleGenerativeLanguage", from: "0.1.0", traits: ["AsyncHTTPClient"])

// Both URLSession and AsyncHTTPClient:
.package(url: "https://github.com/atacan/GoogleGenerativeLanguage", from: "0.1.0", traits: [.defaults, "AsyncHTTPClient"])

// Custom ClientTransport only (zero transport dependencies):
.package(url: "https://github.com/atacan/GoogleGenerativeLanguage", from: "0.1.0", traits: [])
```

## Create a client

```swift
import Foundation
import GoogleGenerativeLanguage
import GoogleGenerativeLanguageTypes

let client = Client.urlSession(
    serverURL: try Servers.Server1.url(),
    authentication: .apiKey("YOUR_API_KEY")
)
```

With the `AsyncHTTPClient` trait enabled, import `GoogleGenerativeLanguage` and use `Client.asyncHTTPClient` or `createClient`:

```swift
import Foundation
import GoogleGenerativeLanguage
import GoogleGenerativeLanguageTypes

let client = Client.asyncHTTPClient(
    serverURL: try Servers.Server1.url(),
    authentication: .apiKey("YOUR_API_KEY")
)
// Convenience helper available under the AsyncHTTPClient trait:
let legacyClient = try createClient(apiKey: "YOUR_API_KEY")
```

Both factories decode fractional-second timestamps and correct upload header escaping. The AsyncHTTPClient factory and `createClient` retain a 20-minute timeout. Runtime configuration, transport configuration, and extra middleware can be supplied explicitly. Direct `Client(...)` initialization needs its own date configuration and upload middleware.

`.apiKey(...)` sends `x-goog-api-key`. `.bearer(...)` supports operations with an upstream bearer alternative; it does not supply an API key for API-key-only operations. The upstream OAuth schemes `google_oauth_code` and `google_oauth_implicit` require custom middleware and the original `Client` initializer. Static credentials and async credential providers are supported.

## Generate content

Choose an available model ID for your project:

```swift
let modelID = "YOUR_MODEL_ID"
let response = try await client.generateContent(
    path: .init(model: modelID),
    body: .json(.init(
        contents: [.init(parts: [.init(text: "Explain Swift concurrency")], role: .user)],
        model: modelID
    ))
)
let text = try response.default.body.json.candidates?.first?.content?.value1.parts?.first?.text
```

`Part` is Google's complete object model. Text, thought signatures, and media metadata can coexist. Reference properties retain the generator's `value1` wrappers, for example:

```swift
let part = Components.Schemas.Part(
    fileData: .init(value1: .init(fileUri: "YOUR_FILE_URI"))
)
```

## Stream content

```swift
let response = try await client.streamGenerateContent(
    path: .init(model: modelID),
    query: .init(_dollar_alt: .sse),
    body: .json(.init(
        contents: [.init(parts: [.init(text: "Write a poem")], role: .user)],
        model: modelID
    ))
)
let events = try response.default.body.textEventStream
    .asDecodedServerSentEventsWithJSONData(of: Components.Schemas.GenerateContentResponse.self)
for try await event in events {
    if let text = event.data?.candidates?.first?.content?.value1.parts?.first?.text {
        print(text, terminator: "")
    }
}
```

Without SSE, the streaming endpoint returns a JSON array. The overlay covers model, tuned-model, and dynamic streaming routes.

## Upload files

```swift
import OpenAPIRuntime

let data = try Data(contentsOf: URL(fileURLWithPath: "image.png"))
let uri = try await uploadFileToGemini(
    client: client, fileData: HTTPBody(data),
    mimeType: "image/png", sizeBytes: data.count
)
```

The helper starts a resumable session and uploads the bytes. The supplied MIME type and byte count are sent in upload headers; an omitted MIME type defaults to `application/octet-stream`.

## Transcribe audio

The [beta Interactions schema](https://ai.google.dev/static/api/interactions.openapi.json) supplies the endpoint used by Google's [transcription guide](https://ai.google.dev/gemini-api/docs/transcribe#rest). Use the same client with the global server URL from `Servers.Server1.url()`:

```swift
let audio = try Data(contentsOf: URL(fileURLWithPath: "sample.mp3"))
let audioURI = try await uploadFileToGemini(
    client: client, fileData: HTTPBody(audio),
    mimeType: "audio/mpeg", sizeBytes: audio.count
)
let interaction = try await client.transcribeAudio(
    fileURI: audioURI,
    mimeType: .audioMpeg,
    configuration: .init(
        languageCodes: ["en-US"],
        mode: .InteractionsTranscriptionMode(.InteractionsVerbatimTranscriptionMode(.init(
            diarizationMode: "speaker", timestampGranularities: ["word"], _type: .verbatim
        )))
    )
)
print(interaction.outputText)
for word in interaction.wordAnnotations {
    print(word.text ?? "", word.speaker ?? "", word.startOffset ?? "", word.endOffset ?? "")
}
```

The helper defaults to `gemini-transcribe-1` (and also accepts `gemini-3.5-transcribe` or future model IDs) and returns the full generated interaction. Omit `configuration` for default transcription. Smart transcription uses `configuration: .init(mode: .case2(.smart))` or `InteractionsSmartTranscriptionMode(sourceText: ..., _type: .smart)` for voice-driven text editing; language hints (`languageCodes`) and custom vocabulary (`customVocabulary`, up to 1,000 terms) are also available. For long recordings (up to 8 hours), pass `background: true` and poll completion with `client.getInteraction(path: .init(apiVersion: "v1beta", id: id))`. Follow Google's documented constraints when combining features.

For direct access, `client.createInteraction(path: .init(apiVersion: "v1beta"), body: ...)` supports inline audio, audio segment offsets (`processing`), other interaction inputs, typed error responses, and SSE with `stream: true`. Decode `response.ok.body.textEventStream` using `asDecodedServerSentEventsWithJSONData(of: Components.Schemas.InteractionsInteractionSseEvent.self)`. `gemini-transcribe-1` also works with `client.generateContent(...)` via `GenerationConfig(audioTranscriptionConfig: .init(...))` and `Part.audioTranscription`.

For real-time streaming (`gemini-transcribe-live-1`), Google serves the Gemini Live API (`BidiGenerateContent`) over WebSockets rather than HTTP REST. `GoogleGenerativeLanguageTypes` includes the generated `Codable` Live API wire models (`BidiGenerateContentClientMessage`, `BidiGenerateContentSetup`, `BidiGenerateContentRealtimeInput`, `BidiGenerateContentServerMessage`, `BidiGenerateContentTranscription`) for use with your own WebSocket client, while this package's generated `Client` covers HTTP REST/SSE endpoints.

Interactions components carry an `Interactions` prefix, such as `Components.Schemas.InteractionsTranscriptionConfig`, to avoid collisions with Discovery types. Existing client products and transport factories serve both APIs. API-key or bearer credentials can authenticate Interactions operations; model strings accept the documented transcription model and future IDs.

## Regenerate

Install `uv`, Swift 6.2+, Python 3, curl, and Speakeasy's `openapi` CLI (`brew install openapi`). Then:

```sh
make prepare-openapi   # Download both official specs, sanitize, overlay, merge, generate
make download-openapi  # Only download and sort; no API key needed
make regenerate        # Regenerate from both checked-in source specs
make build
make test-offline
```

`make regenerate` uses bootstrapper commit `0aa005fbc4417195787003bbf3f16195cc710094`, which includes Swift package traits support ([generator PR #6](https://github.com/atacan/swift-package-generator-based-on-openapi/pull/6)) as well as deprecated property removal, automatic const-only tag inference, and recursive `x-codeSamples` cleanup ([generator PR #5](https://github.com/atacan/swift-package-generator-based-on-openapi/pull/5)). To use the sibling development checkout, including its local changes:

```sh
make regenerate BOOTSTRAPPER='uv run --directory ../swift-package-generator-based-on-openapi swift-bootstrapper'
```

The downloaded sources and editable overlays live in `specifications/discovery/` and `specifications/interactions/`. `make regenerate` sanitizes and overlays each input independently, then `scripts/merge_openapi.py` combines them while preserving existing operation IDs and namespacing added components. It carries Interactions authentication onto each operation so the Discovery root security does not override it.

The root `original_openapi.json` is the generated combined bootstrapper input; `openapi.json` is its final sanitized output. Both are checked in with the generated Swift. The sanitizer removes `x-codeSamples` from these generated specifications while the downloaded originals retain Google's metadata. Per-source intermediates live in ignored `.generation/`. Edit the overlays under `specifications/`; the root `openapi-overlay.json` intentionally has no actions. `generate`, `generate-openapi`, and `overlay-openapi` remain compatibility aliases for full regeneration.

The Discovery overlay retains API-key/OAuth/bearer alternatives, streaming responses, resumable uploads, a role enum, and relaxed model response requirements. The Interactions overlay makes Google's open model enum a string and maps Speakeasy authentication to API-key/bearer alternatives. The bootstrapper infers missing scalar types when converting `const` values, including Interactions union tags; tag typing needs no provider overlay. The Makefile also handles shell failures on macOS GNU Make 3.81. See [MIGRATION.md](MIGRATION.md) for source compatibility changes and validation notes.

Offline tests use stub responses and do not load API keys. The existing live tests require explicit opt-in with exported `RUN_LIVE_TESTS=1` and `GEMINI_API_KEY`; audio tests also need their local fixture paths updated. The migration did not run live API requests.

To run only the live transcription test (defaults to `gemini-transcribe-1`; override with `GEMINI_TRANSCRIPTION_MODEL`), export `GEMINI_API_KEY` and place `60s_speech.wav` in the package root, then run:

```sh
RUN_LIVE_TESTS=1 swift test --enable-all-traits --filter 'TranscriptionLiveTests/transcribesWAVWithGeminiTranscribe'
```

This sends inline WAV audio to `/v1beta/interactions`, with response storage disabled, and checks completed transcription, word timestamps, and speaker annotations. Google can omit the interaction `id` when `store: false`, so that response property is optional in the SDK. Set `GEMINI_TRANSCRIPTION_AUDIO_PATH` to use a different local WAV. Audio fixtures are ignored by Git. The test is skipped unless live tests are explicitly enabled and the API key is exported. Failures report HTTP status and decoding paths without authenticated request headers or the audio body.

Deprecated properties are deleted from the generated SDK, including their initializer parameters and `required` entries. Unused deprecated models are also removed. This changes the public API; use the replacement fields documented by Google. The downloaded originals retain deprecation metadata. The pruned schema members no longer emit Swift deprecation annotations or their compiler warnings. See the migration notes for the removed models.

## License

MIT
