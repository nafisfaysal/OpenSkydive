# Using OpenSkydive

[Build the app](../README.md#quick-start) and look for the parachute in the menu bar. OpenSkydive has no Dock icon. The local build is ad hoc signed by default. Keep the app in `dist` if you plan to use the optional local models.

## Your first task

Select **Practice**. Try `Click Title then type "Sunday ideas" then click Star`. The app uses a built-in note, so the example works without an account, model download or Mac permissions. **Reset** restores the note. **Use Mac** switches back to desktop control.

For desktop tasks, start in **Guide** with a single display and a clean document. Open **Settings → Access** using the sliders icon. Grant only the permissions you need. If macOS asks, quit from the menu bar and reopen. Read [Security and privacy](../SECURITY.md) before sharing a display or approving an action.

| Try this | Where to try it |
| --- | --- |
| `Circle Color` | On the practice note, to see an annotation. |
| `Draw an arrow from File to Edit` | In Guide with both menu labels visible. |
| `Clear marks` | In any mode, to remove annotations. |
| `Press command+f then type "budget"` | In Review, with a document that supports Find. |
| `What do these controls do?` | In Guide with a planner selected. |

Direct commands use English. Join actions with `then` and quote text that contains the word “then”. Try `open`, `click`, `double click`, `right click`, `move to`, `drag A to B`, `scroll down`, `press`, `type`, `point to`, `circle`, `outline`, `note`, `draw an arrow from A to B` or `wait`. If a sequence does not fully parse, the whole request goes to the selected planner. Some shortcuts assume a US keyboard layout.

## Shortcuts and voice

| Shortcut | Action |
| --- | --- |
| Control + Option + Space | Show or hide the panel. Hiding stops the current task. |
| Command + D | Toggle dictation when the panel has focus. |
| Command + , | Open Settings when the panel has focus. |
| Escape twice within a second | Stop work and turn off the microphone. |

To dictate, click the microphone. Select a language that supports on-device recognition under **Settings → General**. If the shortcut is taken, change it there. Use **Stop** in the panel or the menu bar if Escape does not reach the app.

## Local models

Explicit commands use the built-in parser. For other tasks a planner decides what to do next. Apple Intelligence is available on supported Macs running macOS 26 or later with the system model enabled. Apple Intelligence and Qwen read text extracted by Apple Vision.

On Apple silicon, install [uv](https://docs.astral.sh/uv/) and run either or both scripts from the checkout. Allow about 9 GB for both local runtimes plus download caches. The scripts fetch pinned model snapshots and Python dependencies into the ignored `.runtime` folder. Review the scripts before running them.

```sh
./scripts/setup-qwen.command
./scripts/setup-dexter.command
```

Reopen the app. **Try on note** uses Qwen to plan and Dexter to find the Star button. You can also choose Qwen and switch Dexter on independently under **Settings → Model**. Model selections reset when you quit.

[Qwen3 4B](https://huggingface.co/mlx-community/Qwen3-4B-Instruct-2507-4bit) proposes a step from the text. [Dexter-1 0.8B](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) takes a target description and images, then returns a point. Swift checks the step and enforces the active mode. The models and helper software have [separate licenses](../THIRD_PARTY.md).

## Vision providers

Both vision providers receive the instruction, a full image of the selected display, visible labels and recent task context on each planning step. Hide private content first.

- **Ollama** connects to `127.0.0.1:11434`. Start [Ollama](https://ollama.com/) and install a local vision model that supports structured responses, for example `ollama pull qwen3-vl:4b`. Enter that model name in Settings. Check how your server handles requests.
- **OpenAI** requires an API key in Settings or `OPENAI_API_KEY` in the app’s environment. Enable sharing for the session. API charges apply. See [data handling](../SECURITY.md#data-flow) before enabling it.
