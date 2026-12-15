"""Text-only MLX planner. Uses local weights and the app's private pipes."""
import contextlib
import copy
import hashlib
import json
import os
from pathlib import Path
import sys

os.environ.update(HF_HUB_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1", TOKENIZERS_PARALLELISM="false",
                  TRANSFORMERS_OFFLINE="1", DO_NOT_TRACK="1")
import mlx.core as mx
from mlx_lm import load, generate
from mlx_lm.sample_utils import make_sampler

REVISION = "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b"
FORMAT = """
Respond with just one JSON object. Its only key is the next action.
Use the screen's numbered labels. The number after # is the ID. Do not output coordinates.
- To select, operate, or focus a control, click its label. Example: {"click":17}
- To change a setting, first click the control for that property, then inspect the new options on the next turn. Static text shows state.
- In GUIDE ONLY mode, use annotations or explanations instead of input actions.
- For explicit visual guidance only ("show me"), use {"point":17}. Selection and focus require a click.
- doubleClick, rightClick, move, circle and box also take a numeric ID.
- open takes an application name. type takes literal text. key takes a chord such as command+f.
- scroll takes up, down, left or right. wait and clear take an empty string.
- If the goal is satisfied, use {"done":"The change is visible."}. Never repeat a completed action.
- For explanations use note. If uncertain, ask a short question with ask.
"""


def one_action(pairs):
    # Reject extra or duplicate keys before conversion to a dictionary.
    if len(pairs) != 1:
        raise ValueError("expected one action")
    return dict(pairs)


# Only the exact built-in Request.system strings with no preferences are eligible.
# New or modified templates bypass caching until reviewed. ModelWarmTests checks
# both digests against the current Swift templates.
STATIC_SYSTEM_DIGESTS = {
    "501b3f82caadaa6e4da4d6f659492730204c65d8dd46c5ee76e83d2659e83e6b",  # Review / Assist
    "41f61dcd27c68321713599b6d5d8b66b4f958a8dc5435c0e1e2ea674b84c54a0",  # Guide
}


class SystemPrefix:
    """One local, read-only MLX prefix. Never cache conversation or scene tokens."""

    def __init__(self):
        self.tokens = None
        self.cache = None

    def prepare(self, model, tokenizer, messages, prompt):
        system = messages[0]["content"]
        if not system.endswith("User preferences: " + FORMAT):
            return prompt, None
        if hashlib.sha256(system.removesuffix(FORMAT).encode()).hexdigest() not in STATIC_SYSTEM_DIGESTS:
            return prompt, None

        def encode(text):
            add = tokenizer.bos_token is None or not text.startswith(tokenizer.bos_token)
            return tokenizer.encode(text, add_special_tokens=add)

        full = encode(prompt)
        prefix = encode(tokenizer.apply_chat_template(
            messages[:1], tokenize=False, add_generation_prompt=False))
        if not 0 < len(prefix) < len(full) or full[:len(prefix)] != prefix:
            return prompt, None
        if self.tokens != prefix:
            # Cache support is optional. A changed MLX API must not break planning.
            from mlx_lm.models.cache import make_prompt_cache
            cache = make_prompt_cache(model)
            model(mx.array([prefix]), cache=cache)
            mx.eval([layer.state for layer in cache])
            self.tokens, self.cache = prefix, cache
        # Generation appends to and mutates its cache. Never lend it the original.
        return full[len(prefix):], copy.deepcopy(self.cache)


def plan(model, tokenizer, payload, prefix=None):
    messages = [{"role": "system", "content": payload["system"] + FORMAT},
                {"role": "user", "content": payload["prompt"]}]
    if payload.get("completed"):
        messages += [
            {"role": "assistant", "content": "I have already performed these steps: " + json.dumps(payload["completed"])},
            {"role": "user", "content": "Look at the updated screen above. Is my request now complete? If yes, answer with action done and the outcome. Otherwise return the next unperformed action. No explanation outside JSON."},
        ]
    prompt = tokenizer.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
    text = None
    if prefix is not None:
        try:
            suffix, cache = prefix.prepare(model, tokenizer, messages, prompt)
            if cache is not None:
                text = generate(model, tokenizer, prompt=suffix, prompt_cache=cache,
                                max_tokens=440, sampler=make_sampler(temp=0.0), verbose=False)
        except Exception:
            # Never generate from a partial prompt after a failed cache operation.
            prefix.tokens = prefix.cache = None
    if text is None:
        text = generate(model, tokenizer, prompt=prompt, max_tokens=440,
                        sampler=make_sampler(temp=0.0), verbose=False)
    value = json.loads(text, object_pairs_hook=one_action)
    if not isinstance(value, dict):
        raise ValueError("expected an action")
    return value


def main():
    wire = sys.stdout
    with contextlib.redirect_stdout(sys.stderr):
        path = Path(sys.argv[1]) / "hub" / "models--mlx-community--Qwen3-4B-Instruct-2507-4bit" / "snapshots" / REVISION
        model, tokenizer = load(str(path), tokenizer_config={"trust_remote_code": False})
        prefix = SystemPrefix()
        ready = False
        for line in sys.stdin.buffer:
            try:
                payload = json.loads(line)
                if payload == {"op": "warm"}:
                    if not ready:
                        # Exercise the prefill and decode kernels on fixed, local text.
                        generate(model, tokenizer, prompt="Return an empty object.", max_tokens=2,
                                 sampler=make_sampler(temp=0.0), verbose=False)
                    reply = {"ready": True}
                else:
                    reply = plan(model, tokenizer, payload, prefix)
                ready = True
            except Exception:
                reply = {"error": "invalid"}
            print(json.dumps(reply, ensure_ascii=False), file=wire, flush=True)
            line = payload = reply = None


if __name__ == "__main__":
    main()
