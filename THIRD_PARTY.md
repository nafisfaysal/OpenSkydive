# Third-party components

OpenSkydive source and the app's original artwork use the MIT license. The separate local runtime and model downloads retain their upstream licenses. The public source archive contains the integration code and setup scripts and omits the downloaded weights, environments and third-party source trees.

| Component | Role | Attribution and license |
| --- | --- | --- |
| [Steelman Labs Dexter-1 0.8B](https://huggingface.co/SteelmanLabs/Dexter-1-0.8B) | Visual target prediction | Steelman Labs, Apache-2.0. Snapshot `145b45ae6225c1623f0da38c93705b7cb0a6a4c6`. |
| [Dexter server and interfaces](https://github.com/Steelman-Labs/dexter/tree/959f53a545d23359ad28ee374ba9b7fcd1718692) | MLX runner, image and cursor processing | Steelman Labs, Apache-2.0. The optional installer preserves the upstream LICENSE in the runtime. |
| [Qwen3 4B Instruct 2507, MLX 4-bit](https://huggingface.co/mlx-community/Qwen3-4B-Instruct-2507-4bit) | Local text planner | MLX Community conversion of [Qwen3](https://huggingface.co/Qwen/Qwen3-4B-Instruct-2507), Apache-2.0. Snapshot `50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b`. |
| [MLX LM](https://github.com/ml-explore/mlx-lm) | Qwen inference | Apple and contributors, MIT. |
| macOS frameworks and system symbols | App UI, capture, input, speech, OCR and optional Apple Intelligence | System components supplied by Apple. |
| Ollama, OpenAI, Anthropic and Google Gemini | Optional vision providers | Users supply their own local server or API access and choose the provider model. |
| [Freefall](https://github.com/walidboulanouar/freefall/tree/73a42ccf248f223d8be67164eee7735c5767de99) | Optional comparison benchmark | Freefall contributors, [MIT](https://github.com/walidboulanouar/freefall/blob/73a42ccf248f223d8be67164eee7735c5767de99/LICENSE). The benchmark reads a separate checkout. |

The Dexter environment follows the pinned server's uv lockfile. Qwen dependencies are pinned in `scripts/qwen-requirements.txt`. Review the licenses in each installed distribution before separately redistributing an environment or model. The apps, services and trademarks mentioned here belong to their respective owners. This project has no affiliation with OpenAI or Steelman Labs.
