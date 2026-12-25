# Using OpenSkydive

[Build the app](../README.md#quick-start) and look for the parachute in the menu bar. OpenSkydive has no Dock icon. The local build is ad hoc signed by default. Keep the app in `dist` if you plan to use the optional local models.

The panel follows your Mac’s light or dark appearance. It uses Liquid Glass on macOS 26 and a frosted background on earlier supported versions. Turn on **Reduce Transparency** for a solid background. **Reduce Motion** keeps the orb still, hides the moving microphone bars and turns off the animation when you switch modes.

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

### Exact labels

**Settings → Model → Prefer exact labels** is on by default and saved on this Mac. In Practice, ask `Could you click the Star button?` or `Can you circle Color?`. If a single label matches, OpenSkydive uses its position immediately. Guide still draws a mark and desktop clicks still need approval.

<p align="center">
  <img src="previews/exact-labels.png" width="480" alt="Model settings with Prefer exact labels enabled">
</p>

- The shortcut covers clicks, double-clicks, right-clicks, pointing, circling and outlining. It accepts short English requests starting with *can you*, *could you*, *will you* or *would you*. Custom instructions keep polite requests with the planner.
- Matching ignores case and extra spaces. It preserves punctuation inside the label and accents. If both **Save** and **Save button** appear, use `Click "Save button"` for the literal label. If the same label appears twice, give a location or bring one control into view.
- For broader goals, the planner still chooses each step and checks the result. If it selects the same unique control you explicitly named, OpenSkydive can skip Dexter for that step. Missing labels and less specific requests may still need the configured models. OCR can miss or misread a label. Check the preview before approving.

To compare behavior, switch off **Prefer exact labels** and repeat the same request. For a single named click, Dexter may land on the icon beside a label. If the point has no text, the app can use the unique requested label for review. A conflicting label stops that click. **Try on note** and **Test on note** always exercise their selected models, regardless of this switch.

## Canopy

Click the inward arrows on the desktop panel to leave just the Canopy orb. Click it again to return to the panel. Collapsing keeps your draft and does not start listening.

During continuous listening or a desktop task, the panel can shrink to a compact control automatically. Click the orb or its text to see the full transcript and controls. The full panel stays open for Practice, pending approvals, errors and paused work that you can resume.

| Indicator | What it means |
| --- | --- |
| Listening | The microphone is on. The orb reacts to input volume. |
| Thinking | OpenSkydive is checking the screen, planning or between steps. |
| Working | A step is running. |
| Red microphone or display | The microphone or screen feed is active. Both icons can appear together. |

The crossed-out microphone mutes voice. The square **Stop** button ends the task and listening. An approval always shows the proposed action in the full panel. Expanding or collapsing never grants permission.

In **Practice**, try `Circle Color`, then `Draw an arrow from Title to Star`. A label points to the control. On your desktop, the same marks let clicks pass through. Use **Clear marks** to remove them.

## Shortcuts and voice

| Shortcut | Action |
| --- | --- |
| Control + Option + Space | Show or hide the panel. Hiding stops the current task. |
| Shift + Command + M | Collapse or expand the desktop panel while it has focus. |
| Command + D | Toggle continuous listening when the panel has focus. |
| Control + Option + V | Hold to talk while the panel has focus and continuous listening is off. Release V to finish. |
| Command + , | Open Settings when the panel has focus. |
| Escape twice within a second | Stop work and turn off the microphone. |

To dictate, click the waveform button. The bars show the input level as you speak. Click the crossed-out microphone to mute. Select a language that supports on-device recognition under **Settings → General**. If the shortcut is taken, change it there. Use **Stop** in the panel or the menu bar if Escape does not reach the app.

### Listening and interruptions

For a single request, hold the shortcut until the microphone is ready, speak, then release. Release ends recording and asks the recognizer to confirm the final words. Releasing before startup completes cancels the recording. The hold times out after one minute. Use the mic button for first-time permission setup.

In English, continuous listening uses the start of the phrase to recognize requests. For example, `Click Star` can run and `She said click Star` is ignored. Follow-ups such as `the other one` need an earlier turn. This filter can miss requests and mistake nearby conversation for instructions. It cannot tell who is speaking. Other languages skip the English phrase filter.

For a shared space, turn on **Settings → Live → Require “Canopy”** and say `Canopy, click Star` as one phrase. Start each new spoken request with the name. The setting is saved on your Mac and applies to all languages during continuous listening. **Stop** and **cancel** still work without the name. Hold to talk or type to bypass both filters.

With continuous listening, shorter commands need less quiet time than dictated text. Wait for the previous instruction to register before starting another. Speaking during a task cancels outstanding work, including pending approval. Background noise can also interrupt a task. Check for changes that already happened before repeating a command.

### Live settings

- **Prepare the screen while I speak** is off on launch. Enable it to let OpenSkydive read the display under the panel while listening. The compact control shows both icons. The expanded header shows **Mic + screen**. A change of foreground app or display ends this live session, including when a requested app opens. Start listening again in the new app. Practice uses only the sample note.
- **Warm up selected MLX models** starts installed Qwen or Dexter with synthetic data when the mic becomes ready and keeps the selected workers warm while you listen. Disable it to save memory and power. Use a trusted local runtime.
- Mute ends listening. A confirmed task can continue using its screen until it finishes. **Stop** ends both. Hiding the panel also stops both.

### Reading your timings

After a task, mute the mic and open **Activity** using the clock icon. Expand **Timing details** for the full breakdown. The latest timing starts when the instruction is accepted. Speech commands also show the delay from estimated speech end. **Proposal** means the first action is ready for review. **Dispatch** starts the action, including pointer travel. **Action returned** means OpenSkydive finished sending that action. The destination app may still be updating. Approval time is included and shown separately.

**Exact label matches** counts steps resolved from a matching label, including a fallback if Dexter misses. The timing report stores the count without recording label text.

The interruption line measures the interval from detected speech onset or a stop request until the previous run loses permission to send new input. **Clear session** removes the report and history. See [Testing](TESTING.md#latency) for repeatable measurements.

## Local models

Explicit commands use the built-in parser. For other tasks a planner decides what to do next. Apple Intelligence is available on supported Macs running macOS 26 or later with the system model enabled. Apple Intelligence and Qwen read text extracted by Apple Vision.

On Apple silicon, install [uv](https://docs.astral.sh/uv/) and run either or both scripts from the checkout. Allow about 9 GB for both local runtimes plus download caches. The scripts fetch pinned model snapshots and Python dependencies into the ignored `.runtime` folder. Review the scripts before running them.

```sh
./scripts/setup-qwen.command
./scripts/setup-dexter.command
```

Quit and reopen `dist/OpenSkydive.app` after installing. The app searches for the local runtime relative to its location. If you move just the app elsewhere, it may stop finding the models. The planner selection resets when you quit.

| Installed | How to check it in Practice |
| --- | --- |
| Apple Intelligence | In **Settings → Model → Planner**, choose **Apple Intelligence**. Check the availability message and try the [planner check](#check-a-planner). If the system model is unavailable, explicit commands still work. |
| Qwen only | Select **Qwen · MLX**. Look for **Qwen3 4B is installed**. Use the [planner check](#check-a-planner) to exercise Qwen without Dexter. |
| Dexter only | Turn on **Settings → Model → Dexter-1 visual targeting**. Select **Test on note** to try locating Star. Dexter finds controls for a command or planner. |
| Both MLX models | In **Practice**, wait for the app to become idle and press **Reset** if a result is showing. Choose **Try on note** in the **Qwen + Dexter** row. The app asks Qwen to plan a click, Dexter to locate Star and Qwen to check the result. |

[See the model screens](../README.md#screenshots).

[Qwen3 4B](https://huggingface.co/mlx-community/Qwen3-4B-Instruct-2507-4bit) proposes a step from the text. [Dexter-1 0.8B](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) takes a target description and images, then returns a point. Swift checks the step and enforces the active mode. The models and helper software have [separate licenses](../THIRD_PARTY.md).

## Vision providers

Choose **Settings → Model → Planner**. Direct commands such as `Circle Color` work without a paid account. For local planning, choose Apple Intelligence, Qwen or a local Ollama model.

### Ollama

1. Start [Ollama](https://ollama.com/) on this Mac. OpenSkydive uses `http://127.0.0.1:11434/api/chat`.
2. Run `ollama pull qwen3-vl:4b` to install the [example model](https://ollama.com/library/qwen3-vl:4b). Use `ollama list` to confirm the installed name and tag.
3. Choose **Ollama** under **Settings → Model → Planner** and enter `qwen3-vl:4b` in the model field. To switch, enter the exact tag of another installed vision model that supports structured responses.
4. Try the [planner check](#check-a-planner). The app sends images and text to your local server. Check your server’s logging and forwarding settings before using it with private content.

### Cloud setup

| Planner | Default model ID | Environment variable |
| --- | --- | --- |
| [OpenAI](https://platform.openai.com/api-keys) | `gpt-5.4-mini` | `OPENAI_API_KEY` |
| TrustedRouter | `anthropic/claude-haiku-5.5` | `TRUSTEDROUTER_API_KEY` |
| [OpenDesign Go](https://go.open-design.ai/?utm_source=affiliate&utm_medium=creator&utm_campaign=affiliate_evergreen&utm_content=aff_054&ref=81efd39f36bc4e15b4aebd230e23809e) | `gpt-6-luna` | `OPENDESIGN_API_KEY` |
| [MartLLM](https://martllm.com/signup?ref=agent:OpenSkydive&next=/dashboard/keys) | `google/gemini-3.1-flash-lite` | `MARTLLM_API_KEY` |
| [Anthropic Claude](https://platform.claude.com/settings/keys) | `claude-haiku-5-5` | `ANTHROPIC_API_KEY` |
| [Google Gemini](https://aistudio.google.com/apikey) | `gemini-3.5-flash-lite` | `GEMINI_API_KEY` |

1. Switch to **Practice** before setting up sharing. For a clean test, use **Activity → Clear session** and check **Settings → Model → Custom instructions**. Select the provider in **Settings → Model** and check that your account has access to the displayed model. You can substitute a model ID from that provider if it accepts images and structured JSON. Enter a bare model ID, without a URL or `models/` prefix.
2. Enter the matching API key in the secure field or set its environment variable before launching the app. Each provider has its own key. Model IDs are saved on this Mac. Keys stay in memory until you forget them or quit. **Forget key** clears the current in-app copy. A key set in the environment can load again at the next launch.
3. Review [what gets shared](../SECURITY.md#data-flow). Turn on **Share with … for this session**. Switching between Practice and your desktop, changing providers, editing the key or model, hiding the panel or clearing the session turns sharing off.
4. Press **Done** and run the [planner check](#check-a-planner). A cloud request may incur a charge. To test the interface offline, turn sharing off and type `Circle Color` instead.

**What leaves the Mac.** Each cloud planning request can include an image of the **entire selected display** on your Mac, even in Guide mode. It also includes screen labels, the current request, custom instructions and recent context. Hide private windows and notifications before allowing access. Spoken requests are transcribed on device. The cloud planner receives confirmed text. The microphone audio stays on your Mac.

**What stays in the session.** Hiding the panel, editing the key or switching sharing off can leave earlier turns in memory. Those turns can be included when you re-enable sharing with the same provider. **Reset** restores the sample note. Use **Activity → Clear session** to clear history. Custom instructions are saved separately. [Read the privacy guide](../SECURITY.md#data-flow).

### Use an environment variable

The in-app key field is the simplest option. For a terminal launch, quit any running copy first. Export the matching variable from your usual secret manager, then run the executable from the repository root in that same shell.

```sh
./dist/OpenSkydive.app/Contents/MacOS/OpenSkydive
```

OpenSkydive reads variables from its launch environment. It has no `.env` loader. A Finder launch may have a different environment. Keep keys out of terminal history, saved custom instructions, screenshots and issues. Setting a variable does not enable sharing.

### Check a planner

Use **Practice** and click **Reset**. Select the planner and turn off Dexter for this check. If you chose a cloud provider, confirm sharing for the sample note first.

1. Ask `What color is this note?` A fresh note is peach. This question needs a planner.
2. Click **Color** yourself and repeat the question. The note should now be blue. This checks whether the planner recognizes the current state.
3. Mute the microphone, open **Activity** and expand **Timing details** to inspect the most recent request. A direct command such as `Circle Color` can succeed without testing the planner.

Each question can trigger a paid request when using the cloud. Use only a sample note with invented text.

### Troubleshooting

| Symptom | What to check |
| --- | --- |
| The app asks for permission again | Switching between Practice and the desktop clears cloud consent. Check the selected target and provider before sharing again. |
| HTTP 401 or 403 | Check the selected provider, its key and the account’s access to the chosen model. |
| HTTP 404 | Check the bare model ID. For Ollama, match the installed tag from `ollama list`. |
| HTTP 429 | Check the provider’s rate limit, quota and billing before trying again. |
| No valid action returned | Check image input and structured JSON support. Try the default model ID and a fresh Practice note. |
| Local model is missing | Check the app location, the completed setup script and the selected planner. **Try on note** needs both MLX runtimes. |

The [automated tests](TESTING.md#model-providers) use simulated responses for the three cloud APIs and Ollama. Model availability, pricing and live results depend on the provider.
