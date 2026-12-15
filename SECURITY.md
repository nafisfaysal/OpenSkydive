# Security and privacy

OpenSkydive is an experimental desktop automation app. Any app with Accessibility and Screen Recording access can affect real data. Treat each proposed action as untrusted. Start in **Practice**, use **Guide** for explanations and keep **Review** on for your desktop until you understand the workflow.

## Before granting access

- Use an empty test document, a separate desktop or a test account. Hide notifications, passwords, private tabs and messages on the entire display. Content from background windows may be visible.
- Review mode asks before opening an app, clicking, dragging, moving the pointer, using a shortcut, scrolling or typing. Verify the actual text and target. A planner's explanation can be wrong. Assist automates a small set of navigational inputs. An app can interpret standard shortcuts unexpectedly.
- Decline actions involving payments, messages, credentials, permissions, code or deletion unless you understand the effect. Do sensitive operations manually. The app has no shell action and blocks a short list of sensitive foreground apps. These checks cannot identify all sensitive windows, web forms, embedded terminals, custom input fields or privileged dialogs.
- Double Escape and pointer takeover depend on macOS delivering events. The Stop button and menu bar are alternatives. Stop prevents later actions. It cannot undo completed operations, recall a network request or retract input already posted to the OS.
- Model-generated directions, extracted labels and page content can be inaccurate or malicious. A static image, menu transition or delayed app response can defeat stale-target detection. No risk classifier guarantees correctness.

## Data flow

| Data | Handling |
| --- | --- |
| Display | ScreenCaptureKit receives frames for one display while a visual task is active, including time spent reviewing a proposal. Capture excludes this app. The core app does not intentionally save frames to disk. |
| Voice | The mic is opt-in. Speech requests require on-device recognition. Dictated text becomes an ordinary instruction. Selecting an external planner can send that text. Stop or hide the panel to stop listening. |
| Actions | Recent requests, steps and replies live in memory. Activity → Clear session discards the history. Switching between practice, desktop or planners also clears context. Custom instructions, locale, motion speed, shortcut, model names and annotation color use local app preferences. Keep secrets out of them. |
| Apple and MLX | Apple receives extracted labels through the system's on-device model API. Qwen processes text locally. Dexter processes images and a target locally. The Python helpers are separate, unsandboxed processes. Run them only from a trusted checkout. Both start on demand and exit on idle or quit. |
| Ollama | Requests go to port 11434 on this Mac with the selected model name. A local server can log or forward requests. Verify the server and model before enabling it. |
| OpenAI | Requires selection, a key and the sharing toggle. Requests include a screenshot, labels, task context and preferences. The app sets `store` to false and rejects redirects. See the [API data controls](https://developers.openai.com/api/docs/guides/your-data) for provider-side handling. The app does not write the key to its settings. Use Forget key or quit to clear the in-app copy. |

The app has no telemetry service. Debugging tools, system crash reports, swap, provider processes and the OS are outside its data-retention controls. The practice UI check saves images of its own panel only when you pass `--save-panels`. Do not include private data when running tests or sharing issues.

## Revoking access

Quit from the menu bar, then review OpenSkydive in **System Settings → Privacy & Security**. Disable Screen Recording, Accessibility, Microphone and Speech Recognition as appropriate. Revoke a compromised API key with the provider.

## Reporting problems

Send a minimal reproduction privately to the repository maintainer when a private reporting channel exists. Include the app revision, macOS version, planner, mode and expected behavior. Use the sample note, omit secrets and avoid screenshots of real accounts.
