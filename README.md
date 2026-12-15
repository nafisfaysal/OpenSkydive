<p align="center">
  <img src="Resources/Canopy.svg" width="92" height="92" alt="">
</p>
<h1 align="center">OpenSkydive</h1>
<p align="center">
  <strong>Talk to your Mac. Stay in control of every click.</strong><br>
  An open-source alternative to <a href="https://openai.com/index/meet-skydive/">OpenAI Skydive</a> for macOS.
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#choose-your-models">Models</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#performance">Benchmarks</a> ·
  <a href="docs/GUIDE.md">Guide</a> ·
  <a href="SECURITY.md">Privacy</a>
</p>

OpenSkydive is a voice and screen agent for macOS. Say **“Circle Star”** to find the button. Say **“Click Star”** to use it. On your desktop, OpenSkydive previews the click and waits for your approval.

**Run locally without an API key or subscription.** Use Apple Intelligence, Qwen or a local Ollama model. You can also bring your own OpenAI, Anthropic Claude or Google Gemini API key.

<p align="center">
  <img src="docs/previews/practice.gif" width="510" alt="OpenSkydive circles Star, stars the sample note, changes its color and marks the Color button.">
  <br>
  <sub>Practice mode · Scripted text commands in the real app, played back at an edited pace. No desktop access.</sub>
</p>

## Choose how much to delegate

| Mode | What OpenSkydive does |
| --- | --- |
| **Guide** | Explains what you see and draws circles, arrows or labels on your screen. You make the changes. |
| **Review** · default | Shows the next action and waits for **Allow once** before each desktop input. |
| **Assist** | Handles basic navigation on its own. Clicks, drags and typing still need approval. |

Press **Escape twice** to stop. This cannot undo actions already taken.

## Quick start

The current build runs on macOS 14 or later and requires Xcode 26 or newer to compile.

```sh
git clone https://github.com/nafisfaysal/OpenSkydive.git
cd OpenSkydive
./scripts/build.sh
open dist/OpenSkydive.app
```

1. Choose **Practice** and press play. OpenSkydive renames and stars a sample note without a model download or desktop permissions.
2. Choose **Use Mac**. In **Settings → Access**, enable Screen Recording to find controls and Accessibility to send input. Voice also needs Microphone and Speech Recognition.
3. Try **Guide** in an app with a visible File menu. Say or type `Circle File`. Press **Control + Option + Space** to hide or reopen OpenSkydive.

## Choose your models

**Start with a direct command.** OpenSkydive transcribes speech on your Mac and reads visible text with Apple Vision. With [Prefer exact labels](docs/GUIDE.md#exact-labels) on, a request like *“Could you click the Star button?”* can go straight to a unique match. For broader goals, choose a planner in **Settings → Model**.

| Planner | What it sees | Setup |
| --- | --- | --- |
| Apple Intelligence | Text and screen labels | Supported Mac with Apple Intelligence enabled on macOS 26+ |
| Qwen3 4B | Text, screen labels and available control roles | [Install locally with MLX](docs/GUIDE.md#local-models) on Apple silicon |
| Ollama | Image, text and labels | [Run a compatible vision model](docs/GUIDE.md#vision-providers) on this Mac |
| OpenAI | Image, text and labels | [Responses API](docs/GUIDE.md#cloud-setup) |
| Anthropic Claude | Image, text and labels | [Messages API](docs/GUIDE.md#cloud-setup) |
| Google Gemini | Image, text and labels | [Gemini API](docs/GUIDE.md#cloud-setup) |

[Dexter-1](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) is an optional local model for locating controls visually. You can use it alongside a planner.

**Cloud sharing is off by default.** Each cloud planning request can send the entire selected display, instructions and recent context to that provider. API charges may apply. Changing providers, models or keys clears consent. [Check what leaves your Mac](SECURITY.md#data-flow).

## Screenshots

**Canopy** keeps the controls small while you work. Click the orb to expand it or press **Shift + Command + M** while the panel has focus. The microphone and display icons show what’s active. The square stops the session.

<p align="center">
  <img src="docs/previews/orb.png" width="10%" alt="Idle Canopy orb">
  <img src="docs/previews/compact-listening.png" width="28%" alt="Listening to a request to show the Star button">
  <img src="docs/previews/compact-thinking.png" width="28%" alt="Thinking while reading the screen">
  <img src="docs/previews/compact-working.png" width="28%" alt="Working on a request to point to Star">
</p>

The panel follows your Mac’s appearance. It uses Liquid Glass on macOS 26 and a frosted background on earlier supported versions. Select a screenshot to enlarge it.

<table>
  <tr>
    <td width="55%" valign="top" align="center">
      <strong>Light mode</strong><br>
      <img src="docs/previews/light.png" alt="Light panel with the instruction field, microphone and Guide, Review and Assist controls">
      <br><br><strong>Dark mode</strong><br>
      <img src="docs/previews/dark.png" alt="Dark panel with Review selected and a mint waveform button">
      <br><br><strong>Reduce Transparency</strong><br>
      <img src="docs/previews/reduced-transparency.png" alt="The same panel with a solid background and stronger outlines">
    </td>
    <td width="45%" valign="top" align="center">
      <strong>Review an action</strong><br>
      <img src="docs/previews/review.png" alt="OpenSkydive asks to type “Sunday ideas” in the practice note, with Cancel and Allow once buttons">
      <br><br><strong>Live settings</strong><br>
      <img src="docs/previews/live-settings.png" alt="Live settings with Require Canopy, screen preparation and model warmup controls">
    </td>
  </tr>
</table>

Try `Circle Color` or `Draw an arrow from Title to Star` in **Practice**. The labels point to the controls without blocking clicks.

<p align="center">
  <img src="docs/previews/circle.png" width="49%" alt="A mint ring and callout identify the Color button on the practice note">
  <img src="docs/previews/arrow.png" width="49%" alt="An arrow connects the practice note’s title to its Star button">
</p>

## Try a voice command

<p align="center">
  <img src="docs/previews/listening.png" width="550" alt="OpenSkydive transcribing a request with the microphone and screen active">
</p>

In **Practice**, focus the panel, hold **Control + Option + V**, wait for the mic indicator and say *“Click Star.”* Release the keys to finish. For continuous listening, press **Command + D**. Speaking again can interrupt a running task.

In a shared room, turn on **Settings → Live → Require “Canopy”** and say *“Canopy, click Star.”* The English [speech filter](docs/GUIDE.md#listening-and-interruptions) can still mistake conversation for commands. Anyone can say the name. You can always say *“stop”* without it.

**Settings → Live** also lets OpenSkydive prepare the screen while you speak. This is off by default. When enabled, it can read labels and draft a first step locally. It waits for the full instruction, checks the screen again and applies your chosen approval mode.

Stop listening and open **Activity** to see how long recognition, planning and approval took.

## Performance

### OpenSkydive vs. Freefall

We gave both agents **12 requests on two simulated screens** using the same local Qwen3 4B model. OpenSkydive reached the correct control on all 12. [Freefall](https://github.com/walidboulanouar/freefall/tree/73a42ccf248f223d8be67164eee7735c5767de99) reached it on nine. We ran each request ten times on an M4 Pro with 48 GB of memory.

| Screen | OpenSkydive | Freefall |
| --- | ---: | ---: |
| Music player · held out during tuning | 6 of 6 | 5 of 6 |
| Practice note · used to tune OpenSkydive | 6 of 6 | 4 of 6 |

For **“Start the music”**, both agents had to infer that Play was the right button. Median time to the first correct virtual click was **341 ms for OpenSkydive** and **605 ms for Freefall**. For six requests that named the control, OpenSkydive skipped the model entirely.

This measures one action with the text and labels already available. It excludes speech, screen capture, pointer movement and approval. The test covers a small set of commands and does not measure overall desktop performance or Freefall’s Live mode. [Read all 12 requests, inspect the misses and rerun the comparison](benchmarks/README.md).

### How long until the note changes?

In [110 warm Practice trials](docs/TESTING.md#text-to-first-change), OpenSkydive starred the note exactly once per run. At Fast pace the median was **88 ms** for “Click Star” with Apple Vision OCR. For “Please mark this note as a favorite using the Star button,” Qwen used the note’s built-in labels and the exact-label shortcut. The median was **509 ms** to change the note and **1.30 s** to finish checking the result. The first run with both Qwen and Dexter starting cold took **14.64 s** to change the note.

### Voice to first change

In an [earlier Practice test](docs/TESTING.md#speech-replay), we replayed synthetic speech through Apple’s on-device recognizer on the same Mac. All 30 trials starred the note exactly once.

| Request | Listening mode | Timer starts at | Median to change |
| --- | --- | --- | ---: |
| “Click Star” | Hold to talk | Simulated release | **104.5 ms** |
| “Click Star” | Continuous | Last voiced audio | **767 ms** |
| “Could you click the Star button?” | Continuous | Last voiced audio | **901 ms** |

Hold to talk skips the wait for silence. These trials used built-in labels and excluded microphone startup, physical key events, screen capture, model planning and human approval. [See the timing procedure and local model results](docs/TESTING.md#latency).

## How it differs from OpenAI Skydive

[OpenAI Skydive](https://openai.com/index/meet-skydive/) streams live desktop video and voice to its model, even while it acts. OpenSkydive transcribes speech on your Mac and uses a separate planner. It can keep a display stream open between voice commands and checks the screen again for each step. If the screen changes during a decision, the proposed action can be out of date. Check the target before approving.

OpenSkydive is an independent, experimental project unaffiliated with OpenAI.

[Architecture](docs/ARCHITECTURE.md) · [Run the tests](docs/TESTING.md) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE)
