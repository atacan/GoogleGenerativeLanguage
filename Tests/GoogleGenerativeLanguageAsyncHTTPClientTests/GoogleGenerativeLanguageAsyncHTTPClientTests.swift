#if AsyncHTTPClient
// Module compilation check. Behavior is tested in GenerationRegressionTests.
import Foundation
import GoogleGenerativeLanguage
import NIOCore
import OpenAPIAsyncHTTPClient
import OpenAPIRuntime
import Testing

struct AsyncHTTPClientTraitCompilationTests {
    @Test func asyncHTTPClientFactoriesCompile() throws {
        let _: Client = Client.asyncHTTPClient(
            serverURL: URL(string: "https://generativelanguage.googleapis.com")!,
            authentication: .apiKey("offline-placeholder")
        )
        let _: Client = try createClient(apiKey: "offline-placeholder", timeout: .seconds(5))
    }
}
#endif
