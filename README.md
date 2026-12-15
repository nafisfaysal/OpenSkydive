<p align="center">
  <img src="Resources/Canopy.svg" width="92" height="92" alt="">
</p>
<h1 align="center">OpenSkydive</h1>
<p align="center">
  <strong>An open-source alternative to OpenAI Skydive</strong>
</p>
<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#performance">Performance</a> ·
  <a href="docs/GUIDE.md">User guide</a> ·
  <a href="docs/ARCHITECTURE.md">Architecture</a> ·
  <a href="SECURITY.md">Privacy</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

OpenSkydive is a **computer-use agent for macOS**. Tell it what you want to do by voice or text. With your permission, it reads your screen and uses the mouse and keyboard across your apps.

<p align="center">
  <img src="docs/previews/listening.png" width="640" alt="OpenSkydive transcribing “Show me where to star this note” with the microphone and screen active">
</p>

Ask *“Where do I star this note?”* and OpenSkydive can circle the button. Say *“Mark this note as a favorite”* and it can click for you. Both examples use a [planner](#choose-your-models). You can interrupt by speaking again or take over with your mouse.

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

In **Practice**, focus the panel, hold **Control + Option + V**, wait for the mic indicator and say *“Click Star.”* Release the keys to finish. For continuous listening, press **Command + D**. Speaking again can interrupt a running task.

In a shared room, turn on **Settings → Live → Require “Canopy”** and say *“Canopy, click Star.”* The English [speech filter](docs/GUIDE.md#listening-and-interruptions) can still mistake conversation for commands. Anyone can say the name. You can always say *“stop”* without it.

**Settings → Live** also lets OpenSkydive prepare the screen while you speak. This is off by default. When enabled, it can read labels and draft a first step locally. It waits for the full instruction, checks the screen again and applies your chosen approval mode.

Stop listening and open **Activity** to see how long recognition, planning and approval took.

## Choose your models

OpenSkydive can run locally without a ChatGPT account or API key. On Apple silicon, [set up Qwen3 and Dexter-1](docs/GUIDE.md#local-models) to try the full workflow. Qwen3 plans the next step. [Dexter-1](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) finds the control on screen.

**Settings → Model** also offers Apple Intelligence, Ollama and the OpenAI API. If you opt into the OpenAI API, each planning request includes an image of the entire selected display and task context. [See how data is handled](SECURITY.md#data-flow).

## Performance

We timed how long it took to star the **Practice** note on an Apple M4 Pro with 48 GB of memory running macOS 26.6.2. We used **Fast** action speed and stopped the clock when the note’s state changed.

### Voice

We replayed the same synthesized *“Click Star”* through Apple’s on-device speech recognizer. All 20 trials starred the note exactly once.

| Listening mode | Timer starts at | Median | Range |
| --- | --- | ---: | ---: |
| Hold to talk | Simulated key release | **94 ms** | 85–101 ms |
| Continuous | Last voiced audio | **761 ms** | 743–766 ms |

Hold to talk skips the wait for silence. These tests used a direct command and excluded microphone startup, physical key events, screen capture, model planning and human approval. Live desktop latency will vary.

### Text

With the models already loaded, median time from text acceptance to the first change fell **54% with Qwen** and **34% with Qwen + Dexter**. We tested the two builds in separate sessions on the same Mac.

| Method | Warm trials per build | [Earlier build](https://github.com/nafisfaysal/OpenSkydive/tree/e548a1137d6efb96fe3cd70e28df8472a46c31cf) | [Voice update](https://github.com/nafisfaysal/OpenSkydive/tree/f54adba797a7934fac6ccb942873f0d86002d92a) |
| --- | ---: | ---: | ---: |
| Direct command with known labels | 30 | 65 ms | **65 ms** |
| Direct command with Apple Vision OCR | 30 | 79 ms | **81 ms** |
| Qwen with known labels | 10 | 1.26 s | **575 ms** |
| Qwen + Dexter | 10 | 2.89 s | **1.91 s** |

On the first run, loading Qwen and Dexter and starring the note took **7.71 s**. [See the test setup, completion times and reproduction steps](docs/TESTING.md#latency).

## How it compares

[OpenAI Skydive](https://openai.com/index/meet-skydive/) streams live desktop video and voice to its model, even while it acts. OpenSkydive transcribes speech on your Mac and uses a separate planner. It can keep a display stream open between voice commands and checks the screen again for each step. If the screen changes during a decision, the proposed action can be out of date. Check the target before approving.

OpenSkydive is an independent, experimental project unaffiliated with OpenAI.

[Run the tests](docs/TESTING.md) · [MIT license](LICENSE)
