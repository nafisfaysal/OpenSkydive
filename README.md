<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/visuals/canopy-dark.jpg">
    <img src="docs/visuals/canopy-light.jpg" width="100%" alt="OpenSkydive · Talk to your Mac. Guide circles Star on the Sunday ideas note.">
  </picture>
</h1>

<p align="center">
  <strong>An open-source alternative to <a href="https://openai.com/index/meet-skydive/">OpenAI Skydive</a> for macOS.</strong><br>
  Speak or type a request. OpenSkydive reads your screen, shows you the target and asks before it clicks.
</p>

<p align="center">
  <a href="https://nafisfaysal.github.io/OpenSkydive/">Website</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#choose-your-models">Models &amp; API keys</a> ·
  <a href="#performance">Performance</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#roadmap-and-help-wanted">Help wanted</a>
</p>

## Why OpenSkydive?

**Start free on your Mac.** Speech recognition and text detection run locally. Commands like `Circle Star` and `Click Star` work without an account, API key or model download. In [30 warm Practice trials](#performance), the median time from accepting `Click Star` as text to changing the note was **88 ms**, including Apple Vision OCR.

**Choose where to plan.** For broader requests, use Apple Intelligence, Qwen or Ollama locally. You can also connect OpenAI, TrustedRouter, OpenDesign Go, MartLLM, Anthropic Claude or Google Gemini. [Cloud sharing](SECURITY.md#data-flow) is off by default.

## Quick start

The app runs on macOS 14 or later. Building from source requires Xcode 26 or newer.

```sh
git clone https://github.com/nafisfaysal/OpenSkydive.git
cd OpenSkydive
./scripts/build.sh
open dist/OpenSkydive.app
```

<table>
  <tr>
    <td width="52%" align="center" valign="middle">
      <img src="docs/previews/practice.gif" width="100%" alt="OpenSkydive circles Star, stars the sample note, changes its color and marks the Color button.">
      <br><sub>Practice · Scripted text commands at an edited pace</sub>
    </td>
    <td width="48%" valign="middle">
      <strong>Try the Sunday ideas note</strong>
      <p>Click the parachute in the menu bar. Choose <strong>Practice</strong> and press play to rename and star the sample note. Desktop permissions aren’t needed.</p>
      <p>Press <strong>Reset</strong> and try these requests in Review.</p>
      <ol>
        <li><code>Circle Star</code></li>
        <li><code>Click Star then click Color</code></li>
        <li><code>Circle Color</code></li>
      </ol>
      <a href="docs/GUIDE.md#your-first-task">More commands to try</a>
    </td>
  </tr>
</table>

To try the desktop, choose **Use Mac → Guide**. In **Settings → Access**, enable Screen Recording and try `Circle File` with a File menu visible. Enable Accessibility for desktop input. Voice also needs Microphone and Speech Recognition.

## How it works

Imagine Finder is open and **Downloads** appears once in its sidebar. Say or type `Click Downloads`. In **Review**, OpenSkydive can match the label locally and show you the proposed click. Choose **Allow once** and the app checks that the target is still there before clicking.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/visuals/architecture-dark.jpg">
  <img src="docs/visuals/architecture-light.jpg" width="100%" alt="Typed or transcribed requests and screen labels feed a direct match or a planner. In Review, approval and target checks precede a desktop click. Further steps use a fresh observation.">
</picture>

**Under the hood**, SwiftUI and AppKit run the menu bar panel. ScreenCaptureKit supplies frames for visual tasks. Apple Vision turns visible text into numbered labels. The Swift agent can use a direct command, resolve a unique label or ask your chosen planner for one step. Optional Dexter can refine the target locally. Practice uses its own note and skips desktop approval.

[Explore the architecture](docs/ARCHITECTURE.md) · [Follow a click through the code](docs/ARCHITECTURE.md#trace-a-click) · [See the agent loop](Sources/OpenSkydive/Agent.swift)

### Choose how much to delegate

| Desktop mode | What happens when you ask for help |
| --- | --- |
| **Guide** | OpenSkydive explains, points or draws on the screen. You make the changes. |
| **Review** · default | Check each proposed input and choose **Allow once** or **Cancel**. |
| **Assist** | The app can navigate, scroll and open an explicitly named app. Clicks, drags and typing still need approval. |

Press **Escape twice** or use **Stop** to interrupt a task. Stopping cannot undo completed actions. [See the review controls](#screenshots) · [Read the safety notes](SECURITY.md)

## Try a voice command

In **Practice**, focus the panel and hold **Control + Option + V**. Wait for the microphone indicator, say *“Click Star”* and release V. For continuous listening, press **Command + D**. Speaking again can interrupt a running task.

On the desktop, the **Canopy** control shows when OpenSkydive is listening, thinking or working.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/previews/compact-listening.png">
    <img src="docs/previews/light/compact-listening.jpg" width="32%" alt="Listening to a request to show Star">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/previews/compact-thinking.png">
    <img src="docs/previews/light/compact-thinking.jpg" width="32%" alt="Thinking while reading the screen">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/previews/compact-working.png">
    <img src="docs/previews/light/compact-working.jpg" width="32%" alt="Working on a request to point to Star">
  </picture>
</p>

Under **Settings → Live**, you can require the word **“Canopy”** before continuous commands or let OpenSkydive prepare the screen while you speak. Preparation is off by default. It can draft a first step locally, then checks the screen again after you finish. Anyone can say the name. Use hold to talk in a shared room.

Press **Control + Option + Space** to hide or reopen the panel. [Voice and interruption behavior](docs/GUIDE.md#listening-and-interruptions) · [All shortcuts](docs/GUIDE.md#shortcuts-and-voice)

## Choose your models

**Settings → Model → Planner** selects the model that decides the next step. For a simple request like `Click Star`, OpenSkydive can match the visible label directly. Keep [Prefer exact labels](docs/GUIDE.md#exact-labels) on to use that shortcut for supported polite requests too.

### Local models

| Planner | What it receives | How to start |
| --- | --- | --- |
| **Apple Intelligence** | Text and visible labels | Enable Apple Intelligence on a supported Mac running macOS 26+. Choose it in Settings. |
| **Qwen · MLX** (Qwen3 4B) | Text, visible labels and available control roles | On Apple silicon, install [uv](https://docs.astral.sh/uv/getting-started/installation/), run `./scripts/setup-qwen.command` and reopen the app. |
| **Ollama** | Image, text and labels | Start [Ollama](https://ollama.com/), run `ollama pull qwen3-vl:4b`, then enter `qwen3-vl:4b` in Settings. The server runs at `127.0.0.1:11434`. |

**Optional visual targeting.** [Dexter-1](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) helps locate a control in an image. With uv on Apple silicon, run `./scripts/setup-dexter.command`, reopen the app and turn on **Dexter-1 visual targeting**. Select **Test on note** to try Dexter. With both Qwen and Dexter installed, **Practice → Reset → Try on note** tests the pair.

Run the setup commands from the repository root. Keep the app in `dist` so it can find the downloaded models. Budget about 9 GB for both MLX runtimes plus download caches. [Local setup](docs/GUIDE.md#local-models) · [Ollama setup](docs/GUIDE.md#ollama)

To check a local planner, reset the Practice note and ask `What color is this note?` It should answer peach. [See the settings for all six planners](#screenshots).

### Cloud models and API keys

Start in **Practice** with a clean sample note. Choose a provider under **Settings → Model → Planner**. The links below open the provider’s key settings.

| Get an API key | API | Default model ID | Optional environment variable |
| --- | --- | --- | --- |
| [OpenAI](https://platform.openai.com/api-keys) | Responses | `gpt-5.4-mini` | `OPENAI_API_KEY` |
| TrustedRouter | Chat Completions | `anthropic/claude-haiku-5.5` | `TRUSTEDROUTER_API_KEY` |
| [OpenDesign Go](https://go.open-design.ai/?utm_source=affiliate&utm_medium=creator&utm_campaign=affiliate_evergreen&utm_content=aff_054&ref=81efd39f36bc4e15b4aebd230e23809e) | Chat Completions | `gpt-6-luna` | `OPENDESIGN_API_KEY` |
| [MartLLM](https://martllm.com/signup?ref=agent:OpenSkydive&next=/dashboard/keys) | Chat Completions | `google/gemini-3.1-flash-lite` | `MARTLLM_API_KEY` |
| [Anthropic Claude](https://platform.claude.com/settings/keys) | Messages | `claude-haiku-5-5` | `ANTHROPIC_API_KEY` |
| [Google Gemini](https://aistudio.google.com/apikey) | generateContent | `gemini-3.5-flash-lite` | `GEMINI_API_KEY` |

1. Keep the default or enter another model ID from that provider. It must support image input and structured JSON. Use a bare ID without a URL or `models/` prefix.
2. Paste the matching key into the secure **API key** field, or [launch from a shell with the variable set](docs/GUIDE.md#use-an-environment-variable). The app saves model names and keeps keys in memory until you forget them or quit. **Forget key** clears the selected key.
3. Check what’s visible, review **Custom instructions**, then enable **Share with … for this session** and press **Done**.
4. Ask `What color is this note?` A reset note is peach. Click **Color** yourself and ask again. It should now be blue. This exercises the planner. [Troubleshooting](docs/GUIDE.md#troubleshooting)

**Cloud sharing is off by default.** Each cloud planning request may cost money. Practice sends the sample note. On the desktop, the provider can receive the **entire selected display**, even in Guide. Both can include the request, instructions and recent context. Audio stays on your Mac. Switching targets, providers, models or keys clears consent. Use **Activity → Clear session** to remove prior turns. [Data flow](SECURITY.md#data-flow)

The [automated provider tests](docs/TESTING.md#model-providers) simulate cloud and Ollama replies. Live account access, charges and model quality depend on your setup. [Add support for another provider](CONTRIBUTING.md#add-a-model-provider).

## Performance

The same request can take different routes. With **Prefer exact labels** on, “Could you click the Star button?” took **85 ms** to change the Practice note. With it off, Qwen planned the click and Dexter looked for the target. That took **2.49 s**.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/visuals/latency-dark.jpg">
  <img src="docs/visuals/latency-light.jpg" width="100%" alt="Median time from accepted text to the note changing. With exact labels off and on, the polite click took 2.49 s and 85 ms. The favorite request took 2.64 s and 509 ms.">
</picture>

All **110 warm Practice trials** starred the note exactly once. We used an M4 Pro with 48 GB of memory running macOS 26.6.2. The text tests include the action at Fast pace and exclude speech, desktop capture and approval. The first run with Qwen and Dexter starting cold took **14.64 s** to change the note.

[Reproduce the measurements](docs/TESTING.md#text-to-first-change) · [Raw timings](docs/benchmarks/targeting-compact.csv) · [Read your own timings](docs/GUIDE.md#reading-your-timings)

### From text to a changed note

<details>
<summary>All seven paths, from direct commands to Qwen and Dexter</summary>

| Request | How OpenSkydive found Star | Warm runs | Median to change |
| --- | --- | ---: | ---: |
| “Click Star” | Built-in note labels | 30 | **65 ms** |
| “Click Star” | Apple Vision OCR | 30 | **88 ms** |
| “Could you click the Star button?” | OCR with Prefer exact labels on | 10 | **85 ms** |
| “Could you click the Star button?” | OCR with Prefer exact labels off, Qwen and Dexter enabled | 10 | **2.49 s** |
| “Please mark this note as a favorite using the Star button.” | Qwen only, built-in labels | 10 | **551 ms** |
| Same favorite request | Qwen and Dexter enabled, exact labels off | 10 | **2.64 s** |
| Same favorite request | Qwen and Dexter enabled, exact labels on | 10 | **509 ms** |

For the favorite request, Qwen still planned the step. The exact match let it skip Dexter. The full task took **1.30 s** including Qwen’s check of the result.

</details>

### From speech to a changed note

An [earlier build](docs/TESTING.md#speech-replay) replayed synthetic speech through Apple’s on-device recognizer on the same Mac. All 30 trials succeeded using the note’s built-in labels.

| Request | Listening mode | Clock starts at | Median to change |
| --- | --- | --- | ---: |
| “Click Star” | Hold to talk | Simulated key release | **104.5 ms** |
| “Click Star” | Continuous | Last voiced audio | **767 ms** |
| “Could you click the Star button?” | Continuous | Last voiced audio | **901 ms** |

Hold to talk skips the wait for silence. These trials exclude mic startup, physical key events, screen capture, model planning and approval. To check your own session, mute the mic and open **Activity → Timing details**.

### OpenSkydive vs. Freefall

Both apps received the same 12 instructions on two simulated screens. We used the same local Qwen3 4B weights when planning was needed and repeated each request ten times. The numbers below count distinct requests with a correct first action.

| Screen | OpenSkydive | [Freefall](https://github.com/walidboulanouar/freefall/tree/73a42ccf248f223d8be67164eee7735c5767de99) |
| --- | ---: | ---: |
| Music player · held out during tuning | **6 of 6** | 5 of 6 |
| Practice note · used to tune OpenSkydive | **6 of 6** | 4 of 6 |
| Total | **12 of 12** | 9 of 12 |

For **“Start the music”**, both agents called Qwen to find Play. Median time to the first correct virtual click was **341 ms for OpenSkydive** and **605 ms for Freefall**. OpenSkydive skipped planning on six of the twelve requests.

The clock starts with text and labels ready. This comparison excludes speech, capture, approval, pointer movement, task completion and Freefall’s Live mode. It covers two small screens. [Review every request, miss and timing](benchmarks/README.md).

## Roadmap and help wanted

**Recently shipped** · [Claude and Gemini support, shorter Qwen replies and local control roles](https://github.com/nafisfaysal/OpenSkydive/commit/34a8c78c2972d60c0ceb64fa139bb0feadbdc8ef).

**Next priorities** · Test more models on real hardware, reduce startup time and make voice control work for more people. You can help with a test report or a pull request.

- [ ] **Try a planner in Practice.** Run the [note color check](docs/GUIDE.md#check-a-planner). Report the provider, model ID, macOS version and whether both answers were correct. A local Ollama test is welcome.
- [ ] **Add a new benchmark screen.** Build a [synthetic task](Tests/OpenSkydiveTests/RoutingStudy.swift) with duplicate labels or a moving control. Record incorrect clicks and safe stops alongside timing.
- [ ] **Reduce cold starts.** Measure the [first run and warm runs](docs/TESTING.md#text-to-first-change) separately on another Apple silicon Mac. Include the chip, memory, model pair and settings.
- [ ] **Improve voice and language support.** Add a pair of [speech tests](Tests/OpenSkydiveTests/SpeechIntentTests.swift) for a request and a similar phrase that should be ignored. Include the locale.
- [ ] **Test keyboard and accessibility support.** Use VoiceOver or keyboard navigation to open Settings, review a proposed action and cancel it. Report missing labels, unreachable controls or lost focus.
- [ ] **Connect another model provider.** Follow the [adapter checklist](CONTRIBUTING.md#add-a-model-provider) and add offline tests for a valid response, a refusal and a failed request.

[Browse issues](https://github.com/nafisfaysal/OpenSkydive/issues) · [Report a finding](https://github.com/nafisfaysal/OpenSkydive/issues/new) · [Contribution guide](CONTRIBUTING.md)

Please use invented examples. Keep API keys, personal screen captures and private transcripts out of public reports.

## Screenshots

Expand a group to compare light and dark mode. The **64 screenshots** show the app rendered over a sample background with invented requests and simulated microphone levels. API key fields are empty. Select an image to enlarge it.

| Light | Dark | Reduce Transparency |
| :---: | :---: | :---: |
| ![Light mode](docs/previews/light.png) | ![Dark mode](docs/previews/dark.png) | ![Solid panel with Reduce Transparency](docs/previews/reduced-transparency.png) |

**Canopy** folds the panel into an orb. Click it to expand, or press **Shift + Command + M** while the panel has focus. The mic and display indicators show what’s active. The square stops the session.

<p align="center">
  <img src="docs/previews/orb.png" width="10%" alt="Idle Canopy orb, dark mode">
  <img src="docs/previews/compact-listening.png" width="28%" alt="Listening to a request to show Star, dark mode">
  <img src="docs/previews/compact-thinking.png" width="28%" alt="Thinking while reading the screen, dark mode">
  <img src="docs/previews/compact-working.png" width="28%" alt="Working on a request to point to Star, dark mode">
</p>

<details>
<summary><strong>First launch, examples and typed requests</strong></summary>

| Light | Dark |
| :---: | :---: |
| ![First launch with Set up Mac and Practice available, light mode](docs/previews/light/first-run.jpg) | ![First launch with Set up Mac and Practice available, dark mode](docs/previews/dark/first-run.jpg) |
| ![Examples and keyboard shortcuts, light mode](docs/previews/light/examples.jpg) | ![Examples and keyboard shortcuts, dark mode](docs/previews/dark/examples.jpg) |
| ![Circle the File menu in the instruction field, light mode](docs/previews/light/typing.jpg) | ![Circle the File menu in the instruction field, dark mode](docs/previews/dark/typing.jpg) |
| ![A longer request wraps across multiple lines, light mode](docs/previews/light/multiline.jpg) | ![A longer request wraps across multiple lines, dark mode](docs/previews/dark/multiline.jpg) |

</details>

<details>
<summary><strong>Guide, Assist and approval prompts</strong></summary>

| Light | Dark |
| :---: | :---: |
| ![Guide selected for a request to circle the File menu, light mode](docs/previews/light/guide.jpg) | ![Guide selected for a request to circle the File menu, dark mode](docs/previews/dark/guide.jpg) |
| ![Assist selected for scrolling down, light mode](docs/previews/light/assist.jpg) | ![Assist selected for scrolling down, dark mode](docs/previews/dark/assist.jpg) |
| ![Review a request to type Sunday ideas before choosing Cancel or Allow once, light mode](docs/previews/review.png) | ![Review a request to type Sunday ideas before choosing Cancel or Allow once, dark mode](docs/previews/dark/approval.jpg) |
| ![Review the full text of a longer note before typing it, light mode](docs/previews/light/long-approval.jpg) | ![Review the full text of a longer note before typing it, dark mode](docs/previews/dark/long-approval.jpg) |

</details>

<details>
<summary><strong>Practice, annotations and results</strong></summary>

| Light | Dark |
| :---: | :---: |
| ![Practice note with its example command and optional Qwen and Dexter test, light mode](docs/previews/light/practice.jpg) | ![Practice note with its example command and optional Qwen and Dexter test, dark mode](docs/previews/dark/practice.jpg) |
| ![The three-step demo has renamed and starred the note, light mode](docs/previews/light/practice-result.jpg) | ![The three-step demo has renamed and starred the note, dark mode](docs/previews/dark/practice-result.jpg) |
| ![A mint circle marks the Color button, light mode](docs/previews/light/circle.jpg) | ![A mint circle marks the Color button, dark mode](docs/previews/circle.png) |
| ![An arrow leads from the Title field to the Star button, light mode](docs/previews/arrow.png) | ![An arrow leads from the Title field to the Star button, dark mode](docs/previews/dark/arrow.jpg) |

</details>

<details>
<summary><strong>Voice, live preparation and compact controls</strong></summary>

<p align="center">
  <img src="docs/previews/light/orb.jpg" width="10%" alt="Idle Canopy orb, light mode">
  <img src="docs/previews/light/compact-listening.jpg" width="28%" alt="Listening to a request to show Star, light mode">
  <img src="docs/previews/light/compact-thinking.jpg" width="28%" alt="Thinking while reading the screen, light mode">
  <img src="docs/previews/light/compact-working.jpg" width="28%" alt="Working on a request to point to Star, light mode">
</p>

| Light | Dark |
| :---: | :---: |
| ![Expanded transcript, microphone and screen indicators, light mode](docs/previews/light/listening.jpg) | ![Expanded transcript, microphone and screen indicators, dark mode](docs/previews/listening.png) |
| ![Hold to talk, continuous listening, Require Canopy and local preparation, light mode](docs/previews/live-settings.png) | ![Hold to talk, continuous listening, Require Canopy and local preparation, dark mode](docs/previews/dark/live-settings.jpg) |

</details>

<details>
<summary><strong>Apple Intelligence, Qwen and Ollama</strong></summary>

| Light | Dark |
| :---: | :---: |
| ![Apple Intelligence selected with local control targeting options, light mode](docs/previews/light/apple-intelligence.jpg) | ![Apple Intelligence selected with local control targeting options, dark mode](docs/previews/dark/apple-intelligence.jpg) |
| ![Qwen MLX selected with the installed model confirmation, light mode](docs/previews/light/qwen.jpg) | ![Qwen MLX selected with the installed model confirmation, dark mode](docs/previews/dark/qwen.jpg) |
| ![Ollama vision model field and local connection details, light mode](docs/previews/light/ollama.jpg) | ![Ollama vision model field and local connection details, dark mode](docs/previews/dark/ollama.jpg) |

</details>

<details>
<summary><strong>OpenAI, Anthropic Claude and Google Gemini</strong></summary>

| Light | Dark |
| :---: | :---: |
| ![OpenAI model ID and empty API key field with session sharing off, light mode](docs/previews/light/openai.jpg) | ![OpenAI model ID and empty API key field with session sharing off, dark mode](docs/previews/dark/openai.jpg) |
| ![Claude model ID and empty API key field with session sharing off, light mode](docs/previews/light/anthropic.jpg) | ![Claude model ID and empty API key field with session sharing off, dark mode](docs/previews/dark/anthropic.jpg) |
| ![Gemini model ID and empty API key field with session sharing off, light mode](docs/previews/light/gemini.jpg) | ![Gemini model ID and empty API key field with session sharing off, dark mode](docs/previews/dark/gemini.jpg) |

</details>

<details>
<summary><strong>Exact labels and Dexter visual targeting</strong></summary>

<p align="center">
  <img src="docs/previews/exact-labels.png" width="430" alt="Prefer exact labels on and the Dexter setup hint before installation">
  <br><sub>Before installing Dexter, the app shows the setup command. Exact labels work independently.</sub>
</p>

| Light | Dark |
| :---: | :---: |
| ![Qwen with Dexter enabled and the Test on note control, light mode](docs/previews/light/dexter-settings.jpg) | ![Qwen with Dexter enabled and the Test on note control, dark mode](docs/previews/dark/dexter-settings.jpg) |
| ![The local Qwen and Dexter test finished with a starred note, light mode](docs/previews/light/dexter.jpg) | ![The local Qwen and Dexter test finished with a starred note, dark mode](docs/previews/dark/dexter.jpg) |

</details>

<details>
<summary><strong>Access, shortcuts and general preferences</strong></summary>

| Light | Dark |
| :---: | :---: |
| ![Access settings for Screen Recording, Accessibility and voice, light mode](docs/previews/light/access.jpg) | ![Access settings for Screen Recording, Accessibility and voice, dark mode](docs/previews/dark/access.jpg) |
| ![Panel shortcut, speech language, speed, annotation color and step limit, light mode](docs/previews/light/general.jpg) | ![Panel shortcut, speech language, speed, annotation color and step limit, dark mode](docs/previews/dark/general.jpg) |

</details>

<details>
<summary><strong>Activity and timing details</strong></summary>

These are single example runs of the three-step note demo. See [Performance](#performance) for repeated measurements.

| Light | Dark |
| :---: | :---: |
| ![Activity for a three-step Practice run, light mode](docs/previews/light/activity.jpg) | ![Activity for a three-step Practice run, dark mode](docs/previews/dark/activity.jpg) |
| ![Timing details for observation, planning, actions and settling, light mode](docs/previews/light/timing-details.jpg) | ![Timing details for observation, planning, actions and settling, dark mode](docs/previews/dark/timing-details.jpg) |

</details>

## How it differs from OpenAI Skydive

[OpenAI Skydive](https://openai.com/index/meet-skydive/) streams live desktop video and voice to its model while it acts. OpenSkydive transcribes speech on your Mac and uses a separate planner. It can keep a display stream open between commands and checks the screen at each step. If a window changes while the planner is working, check the target again before approving.

We built OpenSkydive out of love for OpenAI’s work. It’s an independent, experimental community project. We’re not affiliated with OpenAI.

[User guide](docs/GUIDE.md) · [Architecture](docs/ARCHITECTURE.md) · [Run the tests](docs/TESTING.md) · [Security and privacy](SECURITY.md) · [MIT license](LICENSE)
