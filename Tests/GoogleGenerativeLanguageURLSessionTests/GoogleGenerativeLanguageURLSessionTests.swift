#if URLSession
// Module compilation check. Behavior is tested in GenerationRegressionTests.
import Foundation
import GoogleGenerativeLanguage
import OpenAPIRuntime
import OpenAPIURLSession
import Testing

struct URLSessionTraitCompilationTests {
    @Test func urlSessionFactoryCompiles() {
        let _: Client = Client.urlSession(
            serverURL: URL(string: "https://generativelanguage.googleapis.com")!,
            authentication: .apiKey("offline-placeholder")
        )
    }
}
#endif
