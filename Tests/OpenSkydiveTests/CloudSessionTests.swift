import XCTest

@testable import OpenSkydive

final class CloudSessionTests: XCTestCase {
    @MainActor func testProviderSwitchNeverReusesConsentOrCredentials() {
        let session = Session()
        let cloud: [Engine] = [.openAI, .trustedRouter, .openDesign, .hopscotch, .anthropic, .gemini]
        for (index, provider) in cloud.enumerated() {
            session.engine = provider
            XCTAssertTrue(provider.vision && provider.cloud)
            XCTAssertFalse(session.cloudOK)
            session.apiKey = "fixture-\(index)"
            XCTAssertTrue(session.options.apiKey.isEmpty)
            session.cloudOK = true
            XCTAssertEqual(session.options.apiKey, "fixture-\(index)")
            XCTAssertEqual(session.options.model, session.modelName.trimmed)
        }
        for (index, provider) in cloud.enumerated() {
            session.engine = provider
            XCTAssertFalse(session.cloudOK)
            XCTAssertTrue(session.options.apiKey.isEmpty)
            XCTAssertTrue(session.apiKey == "fixture-\(index)")
            session.cloudOK = true
            session.apiKey = ""
            XCTAssertFalse(session.cloudOK)
        }
        for provider in Engine.allCases {
            session.engine = provider
            XCTAssertTrue(session.apiKey.isEmpty)
            XCTAssertTrue(session.options.apiKey.isEmpty)
            XCTAssertFalse(session.cloudOK)
        }
    }

    @MainActor func testCloudSelectionStillAllowsOfflineDirectCommands() async throws {
        let session = Session()
        session.switchTarget()
        for engine in Engine.allCases where engine.cloud {
            session.engine = engine
            session.apiKey = ""
            session.start("Circle Color")
            for _ in 0..<100 where session.busy { try await sleepMS(10) }
            XCTAssertFalse(session.busy)
            XCTAssertEqual(session.board.highlight?.start?.id, 3)
            XCTAssertFalse(session.cloudOK)
            XCTAssertFalse(session.error)
            session.clear()
        }
    }

    @MainActor func testMissingKeyAlwaysStopsBeforeCaptureEvenWithConsent() {
        let session = Session()
        for engine in Engine.allCases where engine.cloud {
            session.engine = engine
            session.apiKey = ""
            session.cloudOK = true
            session.start("Describe the icons I see")
            XCTAssertEqual(session.drawer, .settings)
            XCTAssertFalse(session.capture || session.busy)
            XCTAssertTrue(session.activity.isEmpty)
        }
    }

    @MainActor func testRevokingSharingInterruptsAnActiveRun() {
        let session = Session()
        session.switchTarget()
        session.engine = .gemini
        session.apiKey = "fixture"
        session.cloudOK = true
        session.start("Click Star")
        XCTAssertTrue(session.busy)
        session.cloudOK = false
        XCTAssertFalse(session.busy)
        XCTAssertTrue(session.options.apiKey.isEmpty)
        XCTAssertFalse(session.board.starred)
    }

    @MainActor func testTrustedRouterModelChangeAndResetRevokeSharing() {
        let session = Session()
        session.engine = .trustedRouter
        session.apiKey = "fixture"
        let originalModel = session.modelName
        let setting = Engine.trustedRouter.modelSetting!
        let savedModel = UserDefaults.standard.object(forKey: setting.key)
        defer { UserDefaults.standard.set(savedModel, forKey: setting.key) }

        session.cloudOK = true
        session.modelName = originalModel + "-fixture"
        XCTAssertFalse(session.cloudOK)
        XCTAssertTrue(session.options.apiKey.isEmpty)

        session.cloudOK = true
        session.resetConversation()
        XCTAssertFalse(session.cloudOK)
        XCTAssertTrue(session.options.apiKey.isEmpty)
        XCTAssertEqual(session.apiKey, "fixture")
    }

    @MainActor func testOpenDesignModelChangeAndResetRevokeSharing() {
        let session = Session()
        session.engine = .openDesign
        session.apiKey = "fixture"
        let originalModel = session.modelName
        let setting = Engine.openDesign.modelSetting!
        let savedModel = UserDefaults.standard.object(forKey: setting.key)
        defer { UserDefaults.standard.set(savedModel, forKey: setting.key) }

        session.cloudOK = true
        session.modelName = originalModel + "-fixture"
        XCTAssertFalse(session.cloudOK)
        XCTAssertTrue(session.options.apiKey.isEmpty)

        session.cloudOK = true
        session.resetConversation()
        XCTAssertFalse(session.cloudOK)
        XCTAssertTrue(session.options.apiKey.isEmpty)
        XCTAssertEqual(session.apiKey, "fixture")
    }

    @MainActor func testHopscotchModelChangeAndResetRevokeSharing() {
        let session = Session()
        session.engine = .hopscotch
        session.apiKey = "fixture"
        let originalModel = session.modelName
        let setting = Engine.hopscotch.modelSetting!
        let savedModel = UserDefaults.standard.object(forKey: setting.key)
        defer { UserDefaults.standard.set(savedModel, forKey: setting.key) }

        session.cloudOK = true
        session.modelName = originalModel + "-fixture"
        XCTAssertFalse(session.cloudOK)
        XCTAssertTrue(session.options.apiKey.isEmpty)

        session.cloudOK = true
        session.resetConversation()
        XCTAssertFalse(session.cloudOK)
        XCTAssertTrue(session.options.apiKey.isEmpty)
        XCTAssertEqual(session.apiKey, "fixture")
    }

    func testEveryCloudProviderHasDistinctSettings() {
        let cloud = Engine.allCases.filter(\.cloud)
        XCTAssertEqual(Set(cloud), [.openAI, .trustedRouter, .openDesign, .hopscotch, .anthropic, .gemini])
        XCTAssertEqual(Set(cloud.compactMap(\.keyVariable)).count, cloud.count)
        XCTAssertEqual(Set(cloud.compactMap { $0.modelSetting?.key }).count, cloud.count)
        XCTAssertFalse(Engine.ollama.cloud)
        XCTAssertTrue(Engine.ollama.vision)
        XCTAssertFalse(Engine.qwen.vision || Engine.device.vision)
    }
}
