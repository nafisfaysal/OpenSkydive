#if DEBUG
    import XCTest

    @testable import OpenSkydive

    /// Intercept all HTTP traffic, including any unexpected host. The fixture
    /// sees only the Practice note and synthetic provider-specific credentials.
    private final class OfflineVision: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            do {
                let url = try XCTUnwrap(request.url)
                let step = Step(action: .click, target: 3)
                let body = String(decoding: try JSONEncoder().encode(step), as: UTF8.self)
                let object: [String: Any]
                let header: String
                let token: String?
                switch url.host {
                case "127.0.0.1":
                    object = [
                        "message": ["role": "assistant", "content": body],
                        "done": true, "done_reason": "stop",
                    ]
                    header = "Authorization"
                    token = nil
                case "api.openai.com":
                    object = [
                        "status": "completed",
                        "output": [
                            [
                                "type": "message", "role": "assistant", "status": "completed",
                                "content": [["type": "output_text", "text": body]],
                            ]
                        ],
                    ]
                    header = "Authorization"
                    token = "Bearer fixture-OpenAI"
                case "api.trustedrouter.com":
                    object = [
                        "choices": [["finish_reason": "stop", "message": ["role": "assistant", "content": body]]]
                    ]
                    header = "Authorization"
                    token = "Bearer fixture-TrustedRouter"
                case "amr-link.open-design.ai":
                    object = [
                        "choices": [["finish_reason": "stop", "message": ["role": "assistant", "content": body]]]
                    ]
                    header = "Authorization"
                    token = "Bearer fixture-OpenDesign Go"
                case "api.aiapi.network":
                    object = [
                        "choices": [["finish_reason": "stop", "message": ["role": "assistant", "content": body]]]
                    ]
                    header = "Authorization"
                    token = "Bearer fixture-AI-API-(aiapi.network)"
                case "api.anthropic.com":
                    object = [
                        "type": "message", "role": "assistant", "stop_reason": "end_turn",
                        "content": [["type": "text", "text": body]],
                    ]
                    header = "x-api-key"
                    token = "fixture-Anthropic-Claude"
                case "generativelanguage.googleapis.com":
                    object = [
                        "candidates": [
                            ["finishReason": "STOP", "content": ["role": "model", "parts": [["text": body]]]]
                        ]
                    ]
                    header = "x-goog-api-key"
                    token = "fixture-Google-Gemini"
                default: throw DiveError("Unexpected provider")
                }
                let supplied = request.value(forHTTPHeaderField: header)
                let status = supplied == token || supplied == "Bearer size-test" ? 200 : 401
                let payload: [String: Any] = status == 200 ? object : ["error": "private-key-fixture"]
                let data = try JSONSerialization.data(withJSONObject: payload)
                var fields = ["Content-Type": "application/json"]
                if supplied == "Bearer size-test" {
                    fields["Content-Length"] = "2000000"
                }
                let response = try XCTUnwrap(
                    HTTPURLResponse(
                        url: url, statusCode: status,
                        httpVersion: nil, headerFields: fields))
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }

    final class CloudTransportTests: XCTestCase {
        @MainActor func testOversizeHeaderStopsBeforeDecodingAnOtherwiseValidStep() async throws {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [OfflineVision.self]
            let transport = URLSession(configuration: config)
            defer { transport.invalidateAndCancel() }
            let planner = Planner(testSession: transport)
            let options = Options(engine: .openAI, model: "fixture", apiKey: "size-test")
            do {
                _ = try await planner.next(
                    Request(goal: "Select a button", history: [], scene: ModelTests.scene, options: options))
                XCTFail("An oversized response should be rejected.")
            } catch let error as DiveError {
                XCTAssertTrue(error.message.contains("too large"))
            }
        }

        @MainActor func testEveryVisionPlannerReachesPracticeThroughTheOfflineTransport() async throws {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [OfflineVision.self]
            let transport = URLSession(configuration: config)
            defer { transport.invalidateAndCancel() }
            let planner = Planner(testSession: transport)
            for provider in Engine.allCases where provider.vision {
                let session = Session()
                session.engine = provider
                session.apiKey = "fixture-" + provider.rawValue.replacingOccurrences(of: " ", with: "-")
                session.cloudOK = provider.cloud
                var options = session.options
                options.limit = 1
                options.pace = .fast
                let board = PracticeBoard()
                let agent = Agent(desktop: board, planner: planner, review: { _, _ in XCTFail() })
                _ = try await agent.run(goal: "Change the background of this note.", previous: [], options: options)
                XCTAssertEqual(board.revision, 1)
                XCTAssertTrue(board.blue)
                XCTAssertFalse(board.starred)
                guard provider.cloud else { continue }
                options.apiKey = "wrong-token"
                do {
                    _ = try await agent.run(goal: "Change the background of this note.", previous: [], options: options)
                    XCTFail("No input should follow a failed request")
                } catch let error as DiveError {
                    XCTAssertTrue(error.message.contains("401"))
                    XCTAssertFalse(error.message.contains("private-key-fixture"))
                }
                XCTAssertEqual(board.revision, 1)
            }
        }
    }
#endif
