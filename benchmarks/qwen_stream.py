"""Stream the installed Qwen weights for a synthetic, label-only dispatch study.

Reads the two native Freefall prompt messages from stdin. Never puts the
expected target or trial data in the prompt. No network or desktop access.
"""
import contextlib
import copy
import json
import os
from pathlib import Path
import sys

os.environ.update(HF_HUB_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1", DO_NOT_TRACK="1",
                  TRANSFORMERS_OFFLINE="1", TOKENIZERS_PARALLELISM="false")
import mlx.core as mx
from mlx_lm import load, stream_generate
from mlx_lm.models.cache import make_prompt_cache
from mlx_lm.sample_utils import make_sampler


def main():
    wire = sys.stdout
    runtime = Path(__file__).resolve().parents[1] / ".runtime" / "hub"
    weights = (runtime / "models--mlx-community--Qwen3-4B-Instruct-2507-4bit"
               / "snapshots" / "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b")
    with contextlib.redirect_stdout(sys.stderr):
        model, tokenizer = load(str(weights), tokenizer_config={"trust_remote_code": False})
        prefix = cache = None
        for line in sys.stdin.buffer:
            messages = json.loads(line)["messages"]
            if [m["role"] for m in messages] != ["system", "user"]:
                raise ValueError("Expected the two synthetic prompt messages.")
            full = tokenizer.apply_chat_template(messages, tokenize=True, add_generation_prompt=True)
            system = tokenizer.apply_chat_template(messages[:1], tokenize=True, add_generation_prompt=False)
            if not 0 < len(system) < len(full) or full[:len(system)] != system:
                raise ValueError("Unexpected Qwen chat template.")
            # Give both applications a warm system prefix. Do not retain user turns.
            if system != prefix:
                cache = make_prompt_cache(model)
                model(mx.array([system]), cache=cache)
                mx.eval([layer.state for layer in cache])
                prefix = system
            for part in stream_generate(model, tokenizer, prompt=full[len(prefix):],
                                        prompt_cache=copy.deepcopy(cache), max_tokens=440,
                                        sampler=make_sampler(temp=0.0)):
                if part.text:
                    print(json.dumps({"text": part.text}), file=wire, flush=True)
            print('{"done":true}', file=wire, flush=True)


if __name__ == "__main__":
    main()
