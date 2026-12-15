"""Private stdio adapter for a pinned, offline Dexter-1 MLX runtime.

No screen or input APIs. A simulated cursor explores a pair of supplied frames.
The first predicted press proposes a point to the Mac app. Never execute it here.
"""
import base64
import contextlib
import io
import json
import math
import os
from pathlib import Path
import sys
import time

REVISION = "145b45ae6225c1623f0da38c93705b7cb0a6a4c6"
os.environ.update(HF_HUB_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1", TOKENIZERS_PARALLELISM="false",
                  TRANSFORMERS_OFFLINE="1", DO_NOT_TRACK="1")
from PIL import Image, ImageOps
from dexter_server.config import CAPTURE_SIZES, PROBE_INSTRUCTION, PROMPT_DEVICE
from dexter_server.server import load_runner
from dexter_server.session import ConnectionState, JpegFrame, Observation, build_probe
from dexter_model.episode import format_task_prompt


def load(root):
    model = root / "hub" / "models--SteelmanLabs--Dexter-1-0.8B" / "snapshots" / REVISION
    return load_runner(model, "mlx")


def decode(value):
    frame = Image.open(io.BytesIO(base64.b64decode(value, validate=True)), formats=("JPEG",))
    if not (32 <= frame.width <= 4096 and 32 <= frame.height <= 4096):
        raise ValueError("invalid frame")
    return frame.convert("RGB")


def fit(current):
    ratio = current.width / current.height
    size = min(CAPTURE_SIZES, key=lambda s: abs(math.log((s.width / s.height) / ratio)))
    return size.width, size.height


def prepare(image, size):
    scaled = ImageOps.contain(image, size, method=Image.Resampling.LANCZOS)
    x, y = (size[0] - scaled.width) // 2, (size[1] - scaled.height) // 2
    canvas = Image.new("RGB", size, (29, 33, 39))
    canvas.paste(scaled, (x, y))
    buffer = io.BytesIO()
    canvas.save(buffer, "JPEG", quality=92)
    return JpegFrame.read(buffer.getvalue()), (x, y, scaled.width, scaled.height)


def locate(runner, payload):
    task = payload["target"].strip()
    if not 1 <= len(task) <= 180:
        raise ValueError("target length")
    image = decode(payload["frame"])
    size = fit(image)
    frame, (x, y, width, height) = prepare(image, size)
    old = frame
    if payload.get("previous"):
        previous = decode(payload["previous"])
        if previous.size == image.size:
            old, _ = prepare(previous, size)
    # Ask for a click even for a guide. Its proposed press identifies a point.
    prompt = format_task_prompt(f"Click {task}.", "pc", *size)
    state = ConnectionState(runner.checkpoint, prompt)
    state.begin("local")
    cx, cy = payload["cursor"]
    if not (0 <= cx <= 1 and 0 <= cy <= 1):
        raise ValueError("cursor bounds")
    cursor = [(x + cx*width)/size[0], (y + cy*height)/size[1], 0.0, 0.0, 0.0]
    hz = runner.checkpoint.control_hz
    start = time.monotonic()
    index = 0

    def observe(which, row, request=False):
        nonlocal index
        state.observe(Observation("local", which, list(row), index, index/hz, request))
        index += 1

    for _ in range(round(0.2 * hz)):
        observe(old, cursor)
    observe(frame, cursor, True)
    for step in range(6):
        call = state.take_call()
        output = runner.run(call.fire)
        if max(output.task_status[1:]) >= 0.9:
            break
        for i, row in enumerate(output.actions.tolist()):
            if not all(math.isfinite(v) for v in row):
                raise ValueError("nonfinite prediction")
            if row[2] > 0.5 or row[3] > 0.5:
                px, py = (row[0]*size[0]-x)/width, (row[1]*size[1]-y)/height
                if not (0 <= px < 1 and 0 <= py < 1):
                    raise ValueError("outside image")
                return dict(x=px, y=py, passes=step+1, ms=round((time.monotonic()-start)*1000))
            if abs(row[4]) >= 0.5:
                return dict(error="scroll")
            observe(frame, row, i == len(output.actions)-1)
    return dict(error="unresolved")


def main():
    wire = sys.stdout
    with contextlib.redirect_stdout(sys.stderr):
        runner = load(Path(sys.argv[1]).resolve())
        ready = False
        for line in sys.stdin.buffer:
            try:
                payload = json.loads(line)
                if payload == {"op": "warm"}:
                    if not ready:
                        # Exercise one forward pass using only a locally generated blank frame.
                        size = (1280, 800)
                        frame, _ = prepare(Image.new("RGB", size), size)
                        prompt = format_task_prompt(PROBE_INSTRUCTION, PROMPT_DEVICE, *size)
                        runner.run(build_probe(runner.checkpoint, prompt, frame))
                    reply = {"ready": True}
                else:
                    reply = locate(runner, payload)
                ready = True
            except Exception:
                reply = dict(error="inference")
            finally:
                # Do not keep a request alive until a future command arrives.
                line = payload = None
            print(json.dumps(reply, allow_nan=False), file=wire, flush=True)


if __name__ == "__main__":
    main()
