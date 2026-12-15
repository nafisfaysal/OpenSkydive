<p align="center">
  <img src="Resources/Canopy.svg" width="92" height="92" alt="">
</p>
<h1 align="center">OpenSkydive</h1>
<p align="center">A native command bar for macOS. Type a request or say it aloud.</p>
<p align="center">
  <a href="docs/GUIDE.md">User guide</a> ·
  <a href="docs/ARCHITECTURE.md">Architecture</a> ·
  <a href="SECURITY.md">Privacy</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

Use `Circle File` to highlight the File menu. In Review, `Press command+f then type "budget"` opens Find and enters your search after you approve each step. Both commands run locally without a model download or API key.

## Quick start

Build with Xcode 26 or newer. The app runs on macOS 14 and later.

```sh
git clone https://github.com/nafisfaysal/OpenSkydive.git
cd OpenSkydive
./scripts/build.sh
open dist/OpenSkydive.app
```

Choose **Practice** and press play. The sample note changes its title to *Sunday ideas* and gains a star. This runs entirely inside the panel and requires no desktop permissions.

Press **Control + Option + Space** to show or hide the panel. Press **Escape twice** to stop a task.

## On your Mac

Choose **Use Mac** after practicing. In **Settings → Access**, enable Screen Recording to find controls and Accessibility to send input. Voice also needs Microphone and Speech Recognition.

| Mode | What happens |
| --- | --- |
| **Guide** | Shows where to click or explains a control. Your apps stay unchanged. |
| **Review** · default | Shows each proposed input and waits for **Allow once**. |
| **Assist** | Handles basic navigation. Clicks, drags and typing still need approval. |

Check the target before approving. A window can change while a model is thinking. Stopping a task cannot undo an input already sent.

## Optional models

For free-form requests, choose Apple Intelligence, Qwen, Ollama or OpenAI in **Settings → Model**. [Dexter-1](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) can locate controls for any planner. The OpenAI option sends a full display image and task context with each planning request after you opt in.

[Set up local models](docs/GUIDE.md#local-models) · [Run the tests](docs/TESTING.md) · [MIT license](LICENSE)

OpenSkydive is an independent, experimental project inspired by [Skydive](https://openai.com/index/meet-skydive/). It is unaffiliated with OpenAI.
