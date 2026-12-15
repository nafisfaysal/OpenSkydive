import XCTest

@testable import OpenSkydive

final class ProviderTests: XCTestCase {
    func testOllamaStaysLocalWithoutKey() throws {
        let options = Options(engine: .ollama, model: "vision", apiKey: "do-not-send")
        let input = Request(goal: "Read", history: [], scene: ModelTests.scene, options: options)
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:11434/api/chat")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        let data = try XCTUnwrap(request.httpBody)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains(options.apiKey))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.last?["images"] as? [String], ["AQID"])
        XCTAssertNotNil(body["format"])
    }
    func testExplicitOpenAIRequest() throws {
        let options = Options(engine: .openAI, model: "test", apiKey: "placeholder")
        let input = Request(goal: "Read", history: [], scene: ModelTests.scene, options: options)
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/responses")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer placeholder")
        let data = try XCTUnwrap(request.httpBody)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(body["store"] as? Bool, false)
        let format = (body["text"] as? [String: Any])?["format"] as? [String: Any]
        XCTAssertEqual(format?["strict"] as? Bool, true)
        let schema = format?["schema"] as? [String: Any]
        XCTAssertEqual(schema?["additionalProperties"] as? Bool, false)
    }
    func testProviderErrorsAndMalformedActions() throws {
        let invalid = Data(#"{"message":{"content":"{\"action\":\"execute\"}"}}"#.utf8)
        XCTAssertThrowsError(try Planner.decode(invalid, engine: .ollama))
        for response in [
            #"{"status":"incomplete","output":[]}"#,
            #"{"status":"completed","output":[{"type":"message","content":[{"type":"refusal","refusal":"No"}]}]}"#,
            #"{"status":"completed","output":[{"type":"message","content":[{"type":"output_text","text":"{}"}]}]}"#,
        ] { XCTAssertThrowsError(try Planner.decode(Data(response.utf8), engine: .openAI)) }
        for options in [
            Options(engine: .openAI, model: "test"), Options(engine: .ollama, model: "model:cloud"),
            Options(engine: .device, model: "test"), Options(engine: .qwen, model: "test"),
        ] {
            XCTAssertThrowsError(
                try Planner.networkRequest(
                    Request(goal: "Read", history: [], scene: ModelTests.scene, options: options)))
        }
    }
    func testStructuredReplies() throws {
        let step = Step(action: .point, target: 2, reason: "Here")
        let content = String(decoding: try JSONEncoder().encode(step), as: UTF8.self)
        let ollama = try JSONSerialization.data(withJSONObject: ["message": ["content": content]])
        let message: [String: Any] = ["type": "message", "content": [["type": "output_text", "text": content]]]
        let openAI = try JSONSerialization.data(withJSONObject: ["status": "completed", "output": [message]])
        XCTAssertEqual(try Planner.decode(ollama, engine: .ollama), step)
        XCTAssertEqual(try Planner.decode(openAI, engine: .openAI), step)
    }
    @MainActor func testCloudConsent() {
        let session = Session()
        session.engine = .openAI
        session.apiKey = "placeholder"
        session.start("How do I make this text bigger?")
        XCTAssertFalse(session.busy)
        XCTAssertFalse(session.capture)
        XCTAssertEqual(session.drawer, .settings)
        XCTAssertEqual(session.tab, .engine)
        XCTAssertTrue(session.activity.isEmpty)
    }
}
