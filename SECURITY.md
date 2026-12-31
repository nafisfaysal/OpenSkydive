# Security and privacy

OpenSkydive is an experimental desktop automation app. Any app with Accessibility and Screen Recording access can affect real data. Treat each proposed action as untrusted. Start in **Practice**, use **Guide** for explanations and keep **Review** on for your desktop until you understand the workflow.

## Before granting access

- Use an empty test document, a separate desktop or a test account. Hide notifications, passwords, private tabs and messages on the entire display. Content from background windows may be visible.
- Review mode asks before opening an app, clicking, dragging, moving the pointer, using a shortcut, scrolling or typing. Verify the actual text and target. A planner's explanation can be wrong. Assist automates a small set of navigational inputs. An app can interpret standard shortcuts unexpectedly.
- Decline actions involving payments, messages, credentials, permissions, code or deletion unless you understand the effect. Do sensitive operations manually. The app has no shell action and blocks a short list of sensitive foreground apps. These checks cannot identify all sensitive windows, web forms, embedded terminals, custom input fields or privileged dialogs.
- Double Escape and pointer takeover depend on macOS delivering events. The Stop button and menu bar are alternatives. Stop prevents later actions. It cannot undo completed operations, recall a network request or retract input already posted to the OS.
- Model-generated directions, extracted labels and page content can be inaccurate or malicious. A static image, menu transition or delayed app response can defeat stale-target detection. No risk classifier guarantees correctness.

Collapsing to Canopy keeps a live session running. Check the microphone and display indicators, and use **Stop** to end both. **Require “Canopy”** checks the words in a continuous speech request. Anyone within microphone range can say them. This preference cannot identify speakers or prevent background speech from interrupting work. Use hold to talk in a shared space.

## Data flow

| Data | Handling |
| --- | --- |
| Display | ScreenCaptureKit receives frames for one display while a visual task is active, including time spent reviewing a proposal. If you turn on **Settings → Live → Prepare the screen while I speak**, capture can also run between commands while the mic is on. The option resets on launch. Capture excludes this app. The core app does not intentionally save frames to disk. |
| Voice | The mic is opt-in. Speech requests require on-device recognition. Interim text can be used to draft a step with an on-device planner if screen preparation is enabled. Only confirmed text becomes an ordinary instruction. Selecting an external planner can send that text. Stop or hide the panel to stop listening. |
| Actions | Recent requests, steps and replies live in memory. Activity → Clear session discards the history. Switching between practice, desktop or planners also clears context. Custom instructions, the Canopy voice setting, locale, motion speed, shortcut, model names and annotation color use local app preferences. Keep secrets out of them. |
| Apple and MLX | Apple receives extracted labels through the system's on-device model API. Qwen processes text locally. With Accessibility access, the app may add control roles at existing screen labels for Qwen. This lookup requests only the role and verifies the owning process. Dexter processes images and a target locally. The Python helpers are separate, unsandboxed processes. Run them only from a trusted checkout. Selected workers can warm up with synthetic inputs when listening starts and receive periodic status requests while listening. Workers exit after three idle minutes or on quit. The Qwen prefix cache accepts only built-in instructions with empty preferences. |
| Ollama | Requests go to port 11434 on this Mac with the selected model name. A local server can log or forward requests. Verify the server and model before enabling it. |
| OpenAI, TrustedRouter, OpenDesign Go, AI API (aiapi.network), Anthropic Claude and Google Gemini | Each requires selecting a provider, its own key and explicit sharing consent. Planning can send the full selected display, visible labels, task, custom instructions and history, including in Guide. Practice sends its rendered sample instead of your desktop. Speech audio stays on the device. Provider charges and data policies apply. |

Cloud requests use fixed HTTPS endpoints, an ephemeral session and provider-specific authentication headers. Redirects are rejected. When you choose TrustedRouter, OpenDesign Go or AI API (aiapi.network), the gateway routes the planning request to the selected model. The OpenAI adapter sets `store` to false. Check each provider’s terms before sharing private information.

The app keeps separate in-memory keys and saves only model names in preferences. Changing the provider, key, model or target clears sharing consent. Revoking consent cancels the current run. It cannot recall data already sent. **Forget key** removes the selected key from the app. Quit to clear all in-app keys. Remove environment variables separately to prevent a key from loading on the next launch. [Cloud setup](docs/GUIDE.md#cloud-setup) lists supported variables.

The timing report contains durations and execution flags. It is held in memory alongside your separate activity history. The app has no telemetry service. Debugging tools, system crash reports, swap, provider processes and the OS are outside its data-retention controls. The practice UI check saves images of its own panel only when you pass `--save-panels`. Do not include private data when running tests or sharing issues.

## Revoking access

Quit from the menu bar, then review OpenSkydive in **System Settings → Privacy & Security**. Disable Screen Recording, Accessibility, Microphone and Speech Recognition as appropriate. Revoke a compromised API key with the provider.

## Reporting problems

Send a minimal reproduction privately to the repository maintainer when a private reporting channel exists. Include the app revision, macOS version, planner, mode and expected behavior. Use the sample note, omit secrets and avoid screenshots of real accounts.
