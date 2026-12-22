import XCTest

@testable import OpenSkydive

final class ProviderTests: XCTestCase {
    private typealias Object = [String: Any]

    private func input(_ engine: Engine, key: String = "fixture-secret", model: String = "vision") -> Request {
        Request(
            goal: "Where is Archive?", history: ["User: Read the note"], scene: ModelTests.scene,
            options: Options(engine: engine, model: model, apiKey: key))
    }

    private func body(_ request: URLRequest) throws -> Object {
        let data = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? Object)
    }

    private func checkSchema(_ value: Any?) throws {
        let schema = try XCTUnwrap(value as? Object)
        let properties = try XCTUnwrap(schema["properties"] as? Object)
        let action = try XCTUnwrap(properties["action"] as? Object)
        XCTAssertEqual(action["enum"] as? [String], Action.allCases.map(\.rawValue))
        XCTAssertEqual(schema["additionalProperties"] as? Bool, false)
        XCTAssertEqual(
            schema["required"] as? [String], ["action", "endX", "endY", "reason", "target", "text", "x", "y"])
    }

    func testTrustedRouterChatRequest() throws {
        let input = input(.trustedRouter, model: "anthropic/claude-haiku-5.5")
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(request.url?.absoluteString, "https://api.trustedrouter.com/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-secret")
        XCTAssertNil(request.value(forHTTPHeaderField: "x-api-key"))
        XCTAssertNil(request.value(forHTTPHeaderField: "x-goog-api-key"))
        let json = try body(request)
        XCTAssertEqual(json["model"] as? String, input.options.model)
        XCTAssertEqual(json["stream"] as? Bool, false)
        let messages = try XCTUnwrap(json["messages"] as? [Object])
        XCTAssertEqual(messages.compactMap { $0["role"] as? String }, ["system", "user"])
        XCTAssertEqual(messages.first?["content"] as? String, input.visionInstructions)
        let parts = try XCTUnwrap(messages.last?["content"] as? [Object])
        XCTAssertEqual(parts.compactMap { $0["type"] as? String }, ["text", "image_url"])
        XCTAssertEqual(parts.first?["text"] as? String, input.prompt)
        XCTAssertEqual(parts.last?["image_url"] as? [String: String], ["url": "data:image/jpeg;base64,AQID"])
        let format = try XCTUnwrap(json["response_format"] as? Object)
        XCTAssertEqual(format["type"] as? String, "json_schema")
        let schema = try XCTUnwrap(format["json_schema"] as? Object)
        XCTAssertEqual(schema["strict"] as? Bool, true)
        try checkSchema(schema["schema"])
    }

    func testTrustedRouterRequiresOneCompletedAssistantAction() throws {
        func decode(_ message: Object, finish: String = "stop", count: Int = 1) throws -> Step {
            let choices = Array(repeating: ["finish_reason": finish, "message": message] as Object, count: count)
            let data = try JSONSerialization.data(withJSONObject: ["choices": choices])
            return try Planner.decode(data, engine: .trustedRouter)
        }
        let message: Object = ["role": "assistant", "content": answer]
        XCTAssertEqual(try decode(message), Step(action: .point, target: 1, reason: "Here"))
        for finish in ["length", "content_filter", "tool_calls", ""] {
            XCTAssertThrowsError(try decode(message, finish: finish))
        }
        XCTAssertThrowsError(try decode(message, count: 2))
        for (field, value) in [
            ("role", "user"), ("refusal", "No"), ("tool_calls", [["id": "fixture"]]),
            ("content", answer.replacingOccurrences(of: "point", with: "invalid")),
        ] as [(String, Any)] {
            var invalid = message
            invalid[field] = value
            XCTAssertThrowsError(try decode(invalid))
        }
    }

    func testOpenDesignChatRequest() throws {
        let input = input(.openDesign, model: "gpt-6-luna")
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(request.url?.absoluteString, "https://amr-link.open-design.ai/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-secret")
        XCTAssertNil(request.value(forHTTPHeaderField: "x-api-key"))
        XCTAssertNil(request.value(forHTTPHeaderField: "x-goog-api-key"))
        let json = try body(request)
        XCTAssertEqual(json["model"] as? String, input.options.model)
        XCTAssertEqual(json["stream"] as? Bool, false)
        let messages = try XCTUnwrap(json["messages"] as? [Object])
        XCTAssertEqual(messages.compactMap { $0["role"] as? String }, ["system", "user"])
        XCTAssertEqual(messages.first?["content"] as? String, input.visionInstructions)
        let parts = try XCTUnwrap(messages.last?["content"] as? [Object])
        XCTAssertEqual(parts.compactMap { $0["type"] as? String }, ["text", "image_url"])
        XCTAssertEqual(parts.first?["text"] as? String, input.prompt)
        XCTAssertEqual(parts.last?["image_url"] as? [String: String], ["url": "data:image/jpeg;base64,AQID"])
        let format = try XCTUnwrap(json["response_format"] as? Object)
        XCTAssertEqual(format["type"] as? String, "json_schema")
        let schema = try XCTUnwrap(format["json_schema"] as? Object)
        XCTAssertEqual(schema["strict"] as? Bool, true)
        try checkSchema(schema["schema"])
    }

    func testOpenDesignRequiresOneCompletedAssistantAction() throws {
        func decode(_ message: Object, finish: String = "stop", count: Int = 1) throws -> Step {
            let choices = Array(repeating: ["finish_reason": finish, "message": message] as Object, count: count)
            let data = try JSONSerialization.data(withJSONObject: ["choices": choices])
            return try Planner.decode(data, engine: .openDesign)
        }
        let message: Object = ["role": "assistant", "content": answer]
        XCTAssertEqual(try decode(message), Step(action: .point, target: 1, reason: "Here"))
        for finish in ["length", "content_filter", "tool_calls", ""] {
            XCTAssertThrowsError(try decode(message, finish: finish))
        }
        XCTAssertThrowsError(try decode(message, count: 2))
        for (field, value) in [
            ("role", "user"), ("refusal", "No"), ("tool_calls", [["id": "fixture"]]),
            ("content", answer.replacingOccurrences(of: "point", with: "invalid")),
        ] as [(String, Any)] {
            var invalid = message
            invalid[field] = value
            XCTAssertThrowsError(try decode(invalid))
        }
    }

    func testHopscotchChatRequest() throws {
        let input = input(.hopscotch, model: "google-aistudio/gemini-4-neon")
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(request.url?.absoluteString, "https://api.hopscotchlabs.ai/v1/chat/completions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer fixture-secret")
        XCTAssertNil(request.value(forHTTPHeaderField: "x-api-key"))
        XCTAssertNil(request.value(forHTTPHeaderField: "x-goog-api-key"))
        let json = try body(request)
        XCTAssertEqual(json["model"] as? String, input.options.model)
        XCTAssertEqual(json["stream"] as? Bool, false)
        XCTAssertEqual(json["max_tokens"] as? Int, 2048)
        XCTAssertNil(json["max_completion_tokens"])
        let messages = try XCTUnwrap(json["messages"] as? [Object])
        XCTAssertEqual(messages.compactMap { $0["role"] as? String }, ["system", "user"])
        XCTAssertEqual(messages.first?["content"] as? String, input.visionInstructions)
        let parts = try XCTUnwrap(messages.last?["content"] as? [Object])
        XCTAssertEqual(parts.compactMap { $0["type"] as? String }, ["text", "image_url"])
        XCTAssertEqual(parts.first?["text"] as? String, input.prompt)
        XCTAssertEqual(parts.last?["image_url"] as? [String: String], ["url": "data:image/jpeg;base64,AQID"])
        let format = try XCTUnwrap(json["response_format"] as? Object)
        XCTAssertEqual(format["type"] as? String, "json_schema")
        let schema = try XCTUnwrap(format["json_schema"] as? Object)
        XCTAssertEqual(schema["strict"] as? Bool, true)
        try checkSchema(schema["schema"])
    }

    func testHopscotchRequiresOneCompletedAssistantAction() throws {
        func decode(_ message: Object, finish: String = "stop", count: Int = 1) throws -> Step {
            let choices = Array(repeating: ["finish_reason": finish, "message": message] as Object, count: count)
            let data = try JSONSerialization.data(withJSONObject: ["choices": choices])
            return try Planner.decode(data, engine: .hopscotch)
        }
        let message: Object = ["role": "assistant", "content": answer]
        XCTAssertEqual(try decode(message), Step(action: .point, target: 1, reason: "Here"))
        for finish in ["length", "content_filter", "tool_calls", ""] {
            XCTAssertThrowsError(try decode(message, finish: finish))
        }
        XCTAssertThrowsError(try decode(message, count: 2))
        for (field, value) in [
            ("role", "user"), ("refusal", "No"), ("tool_calls", [["id": "fixture"]]),
            ("content", answer.replacingOccurrences(of: "point", with: "invalid")),
        ] as [(String, Any)] {
            var invalid = message
            invalid[field] = value
            XCTAssertThrowsError(try decode(invalid))
        }
    }

    func testClaudeMessage() throws {
        let input = input(.anthropic, model: "claude-haiku-5-5")
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        let json = try body(request)
        XCTAssertEqual(json["model"] as? String, input.options.model)
        XCTAssertEqual(json["system"] as? String, input.visionInstructions)
        XCTAssertNotNil(json["max_tokens"] as? Int)
        let message = try XCTUnwrap((json["messages"] as? [Object])?.first)
        XCTAssertEqual(message["role"] as? String, "user")
        let parts = try XCTUnwrap(message["content"] as? [Object])
        XCTAssertEqual(parts.compactMap { $0["type"] as? String }, ["image", "text"])
        let source = try XCTUnwrap(parts.first?["source"] as? [String: String])
        XCTAssertEqual(source, ["type": "base64", "media_type": "image/jpeg", "data": "AQID"])
        XCTAssertEqual(parts.last?["text"] as? String, input.prompt)
        let config = try XCTUnwrap(json["output_config"] as? Object)
        let format = try XCTUnwrap(config["format"] as? Object)
        XCTAssertEqual(format["type"] as? String, "json_schema")
        try checkSchema(format["schema"])
    }

    func testGeminiGenerateContent() throws {
        let input = input(.gemini, model: "gemini-3.5-flash-lite")
        let request = try Planner.networkRequest(input)
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent")
        let json = try body(request)
        let system = try XCTUnwrap(json["systemInstruction"] as? Object)
        XCTAssertEqual((system["parts"] as? [Object])?.first?["text"] as? String, input.visionInstructions)
        let message = try XCTUnwrap((json["contents"] as? [Object])?.first)
        XCTAssertEqual(message["role"] as? String, "user")
        let parts = try XCTUnwrap(message["parts"] as? [Object])
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts.first?["inlineData"] as? [String: String], ["mimeType": "image/jpeg", "data": "AQID"])
        XCTAssertEqual(parts.last?["text"] as? String, input.prompt)
        let config = try XCTUnwrap(json["generationConfig"] as? Object)
        XCTAssertEqual(config["responseMimeType"] as? String, "application/json")
        try checkSchema(config["responseJsonSchema"])
    }

    func testKeysAppearOnlyInSelectedProviderHeader() throws {
        let fields: [Engine: String] = [.openAI: "Authorization", .anthropic: "x-api-key", .gemini: "x-goog-api-key"]
        for engine in [Engine.ollama, .openAI, .anthropic, .gemini] {
            let input = input(engine)
            let request = try Planner.networkRequest(input)
            let key = input.options.apiKey
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            XCTAssertFalse(try XCTUnwrap(request.url?.absoluteString).contains(key))
            XCTAssertFalse(String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self).contains(key))
            for (provider, field) in fields {
                let expected = provider == .openAI ? "Bearer " + key : key
                XCTAssertEqual(request.value(forHTTPHeaderField: field), engine == provider ? expected : nil)
            }
        }
    }

    func testRejectsInvalidModelIDsAndCredentials() {
        for engine in [Engine.anthropic, .gemini] {
            for model in ["", ".", "..", "a..b", "../other", "x?key=other", "x%2Fy", "x:other", "x#y", "x\n", "a b"] {
                XCTAssertThrowsError(try Planner.networkRequest(input(engine, model: model)), model)
            }
        }
        for engine in [Engine.openAI, .trustedRouter, .openDesign, .hopscotch, .anthropic, .gemini] {
            for key in ["", "  ", "in valid", "key\r\nHeader: injected", "\u{0}bad", "non-ascii-é"] {
                XCTAssertThrowsError(try Planner.networkRequest(input(engine, key: key)))
            }
        }
    }

    private let answer = #"{"action":"point","text":"","target":1,"x":-1,"y":-1,"endX":-1,"endY":-1,"reason":"Here"}"#

    private func claude(_ blocks: [Object], stop: String = "end_turn") throws -> Data {
        let response: Object = [
            "id": "msg_fixture", "model": "claude-haiku-5-5", "type": "message", "role": "assistant",
            "content": blocks, "stop_reason": stop, "stop_sequence": NSNull(),
        ]
        return try JSONSerialization.data(withJSONObject: response)
    }

    private func gemini(_ parts: [Object], finish: String = "STOP", blocked: Bool = false) throws -> Data {
        let candidate: Object = [
            "content": ["role": "model", "parts": parts], "finishReason": finish,
            "safetyRatings": [["category": "HARM_CATEGORY_HARASSMENT", "blocked": blocked]],
        ]
        return try JSONSerialization.data(withJSONObject: ["candidates": [candidate]])
    }

    func testStructuredVisionAnswers() throws {
        let expected = Step(action: .point, target: 1, reason: "Here")
        let text = ["type": "text", "text": answer]
        let thinking = ["type": "thinking", "thinking": "", "signature": "opaque"]
        XCTAssertEqual(try Planner.decode(claude([text]), engine: .anthropic), expected)
        XCTAssertEqual(try Planner.decode(claude([thinking, text]), engine: .anthropic), expected)
        let reply = try gemini([["text": answer, "thoughtSignature": "opaque"]])
        XCTAssertEqual(try Planner.decode(reply, engine: .gemini), expected)
    }

    func testClaudeRejectsIncompleteRefusedAndMixedReplies() throws {
        let text = ["type": "text", "text": answer]
        let tool: Object = ["type": "tool_use", "name": "click", "input": ["id": 1]]
        for stop in ["refusal", "max_tokens", "tool_use", "pause_turn", ""] {
            let data = try claude([text], stop: stop)
            XCTAssertThrowsError(try Planner.decode(data, engine: .anthropic))
        }
        for blocks: [Object] in [[], [text, text], [tool, text], [text, tool]] {
            let data = try claude(blocks)
            XCTAssertThrowsError(try Planner.decode(data, engine: .anthropic))
        }
    }

    func testGeminiRejectsBlockedIncompleteAndMixedReplies() throws {
        let text = ["text": answer]
        for finish in ["SAFETY", "MAX_TOKENS", "RECITATION", "OTHER", ""] {
            let data = try gemini([text], finish: finish)
            XCTAssertThrowsError(try Planner.decode(data, engine: .gemini))
        }
        let tool: Object = ["functionCall": ["name": "click"]]
        for parts: [Object] in [[], [text, text], [text, tool], [["text": answer, "thought": true]]] {
            let data = try gemini(parts)
            XCTAssertThrowsError(try Planner.decode(data, engine: .gemini))
        }
        let blocked = try gemini([text], blocked: true)
        XCTAssertThrowsError(try Planner.decode(blocked, engine: .gemini))
        let normal = try XCTUnwrap(JSONSerialization.jsonObject(with: gemini([text])) as? Object)
        var flagged = normal
        flagged["promptFeedback"] = ["blockReason": "SAFETY"]
        let badPrompt = try JSONSerialization.data(withJSONObject: flagged)
        XCTAssertThrowsError(try Planner.decode(badPrompt, engine: .gemini))
        let candidates = try XCTUnwrap(normal["candidates"] as? [Object])
        let ambiguous = try JSONSerialization.data(withJSONObject: ["candidates": candidates + candidates])
        XCTAssertThrowsError(try Planner.decode(ambiguous, engine: .gemini))
    }

    func testVisionOutputMustMatchActionSchema() throws {
        for value in [
            "not JSON", "{}", answer + answer,
            answer.replacingOccurrences(of: "point", with: "invalid"),
            answer.replacingOccurrences(of: #""target":1"#, with: #""target":-4"#),
            answer.replacingOccurrences(of: #""x":-1"#, with: #""x":3000"#),
            answer.replacingOccurrences(of: "{", with: #"{"extra":true,"#),
        ] {
            let a = try claude([["type": "text", "text": value]])
            let g = try gemini([["text": value]])
            XCTAssertThrowsError(try Planner.decode(a, engine: .anthropic))
            XCTAssertThrowsError(try Planner.decode(g, engine: .gemini))
        }
    }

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
            #"{"status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"refusal","refusal":"No"}]}]}"#,
            #"{"status":"completed","output":[{"type":"message","role":"assistant","status":"completed","content":[{"type":"output_text","text":"{}"}]}]}"#,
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
    func testOpenAIRequiresFinalAssistantOutput() throws {
        func data(_ changes: Object = [:], details: Any = NSNull()) throws -> Data {
            var message: Object = [
                "type": "message", "status": "completed", "role": "assistant", "phase": "final_answer",
                "content": [["type": "output_text", "text": answer]],
            ]
            message.merge(changes) { _, value in value }
            let root: Object = [
                "status": "completed", "incomplete_details": details,
                "output": [["type": "reasoning"], message],
            ]
            return try JSONSerialization.data(withJSONObject: root)
        }
        XCTAssertEqual(try Planner.decode(data(), engine: .openAI).action, .point)
        XCTAssertEqual(try Planner.decode(data(["phase": NSNull()]), engine: .openAI).action, .point)
        for change in [["status": "incomplete"], ["role": "user"], ["phase": "commentary"]] {
            let payload = try data(change)
            XCTAssertThrowsError(try Planner.decode(payload, engine: .openAI))
        }
        let truncated = try data(details: ["reason": "max_output_tokens"])
        XCTAssertThrowsError(try Planner.decode(truncated, engine: .openAI))
    }
    func testStructuredReplies() throws {
        let step = Step(action: .point, target: 2, reason: "Here")
        let content = String(decoding: try JSONEncoder().encode(step), as: UTF8.self)
        let ollama = try JSONSerialization.data(withJSONObject: ["message": ["content": content]])
        let message: [String: Any] = [
            "type": "message", "role": "assistant", "status": "completed",
            "content": [["type": "output_text", "text": content]],
        ]
        let openAI = try JSONSerialization.data(withJSONObject: ["status": "completed", "output": [message]])
        XCTAssertEqual(try Planner.decode(ollama, engine: .ollama), step)
        XCTAssertEqual(try Planner.decode(openAI, engine: .openAI), step)
    }
    @MainActor func testCloudConsent() {
        for engine in [Engine.openAI, .trustedRouter, .openDesign, .hopscotch, .anthropic, .gemini] {
            let session = Session()
            session.engine = engine
            session.apiKey = "placeholder"
            session.start("How do I make this text bigger?")
            XCTAssertFalse(session.busy)
            XCTAssertFalse(session.capture)
            XCTAssertEqual(session.drawer, .settings)
            XCTAssertEqual(session.tab, .engine)
            XCTAssertTrue(session.activity.isEmpty)
        }
    }
}
