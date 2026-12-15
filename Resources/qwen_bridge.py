"""Text-only MLX planner. Uses local weights and the app's private pipes."""
import contextlib
import json
import os
from pathlib import Path
import sys

os.environ.update(HF_HUB_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1", TOKENIZERS_PARALLELISM="false",
                  TRANSFORMERS_OFFLINE="1", DO_NOT_TRACK="1")
from mlx_lm import load, generate
from mlx_lm.sample_utils import make_sampler

REVISION = "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b"
FORMAT = """
Use the English action names exactly. Return ONE JSON object only. No markdown.
For example, to activate Save with visible label ID 17 return {"action":"click","target":17,"text":""}
When the change is already made, return {"action":"done","target":0,"text":"The requested change is visible."}
The object must have exactly the keys action (string), target (integer), text (string).
When using click, doubleClick, rightClick, move, point, box or circle, target MUST be a visible label ID (the number BEFORE @). Never invent coordinates or IDs.
For other actions target is 0. For open, text is the exact Mac application name.
For type, text is the literal content. For key, use a chord like command+f or tab.
For scroll, text is up, down, left or right. Use wait to let the app update.
For note, ask and done, put your answer in text. Use done with a brief description of the result if the requested state is already visible. For a question about the screen, answer with done or point. For a requested action, actually take a step toward it. If an action already appears in the latest history, check the current screen before repeating it.
"""


def plan(model, tokenizer, payload):
    messages = [{"role": "system", "content": payload["system"] + FORMAT},
                {"role": "user", "content": payload["prompt"]}]
    if payload.get("completed"):
        messages += [
            {"role": "assistant", "content": "I have already performed these steps: " + json.dumps(payload["completed"])},
            {"role": "user", "content": "Look at the updated screen above. Is my request now complete? If yes, answer with action done and the outcome. Otherwise return the next unperformed action. No explanation outside JSON."},
        ]
    prompt = tokenizer.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
    text = generate(model, tokenizer, prompt=prompt, max_tokens=440, sampler=make_sampler(temp=0.0), verbose=False)
    value = json.loads(text)
    if set(value) != {"action", "target", "text"} or type(value["target"]) is not int:
        raise ValueError("invalid step")
    return value


def main():
    wire = sys.stdout
    with contextlib.redirect_stdout(sys.stderr):
        path = Path(sys.argv[1]) / "hub" / "models--mlx-community--Qwen3-4B-Instruct-2507-4bit" / "snapshots" / REVISION
        model, tokenizer = load(str(path), tokenizer_config={"trust_remote_code": False})
        for line in sys.stdin.buffer:
            try:
                reply = plan(model, tokenizer, json.loads(line))
            except Exception:
                reply = {"error": "invalid"}
            print(json.dumps(reply, ensure_ascii=False), file=wire, flush=True)
            line = reply = None


if __name__ == "__main__":
    main()
