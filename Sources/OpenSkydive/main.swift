import AppKit

MainActor.assumeIsolated {
    let application = NSApplication.shared
    if CommandLine.arguments.contains("--practice-test") {
        // Keep real model names and custom instructions out of fixture views.
        UserDefaults.standard.setVolatileDomain(
            [
                "requireCanopy": false, "instructions": "", "ollama": "qwen3-vl:4b", "openai": "gpt-5.4-mini",
                "trustedRouterModel": "anthropic/claude-haiku-5.5",
                "openDesignModel": "gpt-6-luna",
                "hopscotchModel": "google-aistudio/gemini-4-neon",
                "anthropicModel": "claude-haiku-5-5", "geminiModel": "gemini-3.5-flash-lite",
                "locale": "en-US", "pace": "Balanced", "ink": "Mint", "shortcut": "⌃⌥Space",
            ], forName: UserDefaults.argumentDomain)
    }
    let appDelegate = WindowController()
    application.delegate = appDelegate
    application.setActivationPolicy(.accessory)
    withExtendedLifetime(appDelegate) { application.run() }
}
