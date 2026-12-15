<p align="center">
  <img src="Resources/Canopy.svg" width="92" height="92" alt="">
</p>
<h1 align="center">OpenSkydive</h1>
<p align="center">
  <strong>An open-source alternative to OpenAI Skydive</strong>
</p>
<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="docs/GUIDE.md">User guide</a> ·
  <a href="docs/ARCHITECTURE.md">Architecture</a> ·
  <a href="SECURITY.md">Privacy</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

OpenSkydive is a **computer-use agent** that can show you how to do a task or do it for you. Describe what you want by voice or text. With your permission, it reads your screen and uses the mouse and keyboard to work across your apps.

With a model enabled, ask *“Where do I star this note?”* and OpenSkydive can circle the button. Say *“Mark this note as a favorite”* and it can click for you. Watch each step, change direction mid-task or take over with your mouse.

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

OpenSkydive can run locally without a ChatGPT account or API key. On Apple silicon, [set up Qwen3 and Dexter-1](docs/GUIDE.md#local-models) to try the full workflow. Qwen3 plans the next step. [Dexter-1](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) finds the control on screen.

**Settings → Model** also offers Apple Intelligence, Ollama and the OpenAI API. If you opt into the OpenAI API, each planning request includes an image of the entire selected display and task context. [See how data is handled](SECURITY.md#data-flow).

## How it compares

[OpenAI Skydive](https://openai.com/index/meet-skydive/) streams live desktop video and voice to its model, even while it acts. OpenSkydive transcribes speech locally and checks the screen one step at a time. If the screen changes during a decision, the proposed action can be out of date. Check the target before approving.

OpenSkydive is an independent, experimental project unaffiliated with OpenAI.

[Run the tests](docs/TESTING.md) · [MIT license](LICENSE)
