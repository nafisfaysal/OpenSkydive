"""Route synthetic requests through Freefall's pinned Python Brain.

Run with Python 3.11+ in an empty environment. See --help for options.
Only the reviewed modules are loaded. No package setup, native client, hardware,
network, screenshot, credentials, or real input are needed. No dependency installs.
"""

import argparse
import asyncio
import csv
import hashlib
import json
import math
import statistics
import sys
import time
from pathlib import Path
from types import ModuleType

REVISION = "73a42ccf248f223d8be67164eee7735c5767de99"
MODULES = """types clock act.keys act.mapping commands act.events safety.killswitch
act.executor decide.base decide.local safety.gate providers.base providers.fake tasks
telemetry capture.ring elements brain.prompt brain.loop""".split()
DIGEST = "4e853e255d1b1ea327c038a360774b6f9d4bb4eb9e92cca0846746459351f69d"

CASES = {
    "color": ("Click Color", 3),
    "title": ("Could you click the Title field?", 1),
    "star": ("Please mark this note as a favorite using the Star button.", 2),
}
PLANNER_CASES = {
    "rename": ("Select the field where I can rename this note.", 1),
    "background": ("Change the note background from peach to blue.", 3),
    "favorite": ("Add this note to my favorites.", 2),
}
# PracticeBoard at revision 0. Only the first three controls are interactive.
LABELS = [
    ("Title", "AXTextField", 18, 19, 290, 52),
    ("Star", "AXButton", 354, 16, 92, 34),
    ("Color", "AXButton", 354, 59, 92, 34),
    ("Untitled", "AXStaticText", 18, 42, 270, 30),
    ("Unstarred", "AXStaticText", 18, 95, 105, 23),
    ("Peach", "AXStaticText", 145, 95, 80, 23),
]
SIZE = (464, 134)
FIELDS = "project task provider delay_ms trial elapsed_us planner_calls ok".split()


def load_freefall(source_path):
    """Check all bytes before loading. Avoid optional package initializers."""
    root = Path(source_path) / "src" / "freefall"
    sources = {}
    check = hashlib.sha256()
    for module in MODULES:
        rel = "tasks/__init__.py" if module == "tasks" else module.replace(".", "/") + ".py"
        data = (root / rel).read_bytes()
        check.update(hashlib.sha256(data).digest())
        sources["freefall." + module] = data
    if check.hexdigest() != DIGEST:
        raise ValueError(f"Expected clean Freefall sources from {REVISION}")
    if any(n == "freefall" or n.startswith("freefall.") for n in sys.modules):
        raise RuntimeError("Run in a fresh Python process.")

    def register(name, package=False):
        mod = ModuleType(name)
        parent, _, attr = name.rpartition(".")
        mod.__package__ = name if package else parent
        if package:
            mod.__path__ = []  # never import other checkout files
        sys.modules[name] = mod
        if parent:
            setattr(sys.modules[parent], attr, mod)
        return mod

    register("freefall", True)
    for name, data in sources.items():
        parent = name.rpartition(".")[0]
        if parent not in sys.modules:
            register(parent, True)
        mod = register(name)
        exec(compile(data, name, "exec"), vars(mod))


class Note:
    """A virtual sink. No path to an OS input backend."""
    def __init__(self):
        from freefall.act.events import HeldState
        from freefall.safety.killswitch import KillSwitch

        self.held = HeldState()
        self.killswitch = KillSwitch()
        self.actions = []
        self.active = set()

    def release_all(self):
        return []

    async def execute(self, cmd, frame):
        entered = time.perf_counter_ns()
        from freefall.act.executor import ExecResult

        if cmd.verb in {"done", "say"}:
            return ExecResult(cmd)
        args = cmd.args
        hit = None
        if cmd.verb == "el_press" or (cmd.verb == "el_focus" and args["el"] == 1 and LABELS[0][1] == "AXTextField"):
            hit = args["el"]
        elif cmd.verb == "click" and args["button"] == "left" and args["count"] == 1:
            for n, (_, _, x, y, w, h) in enumerate(LABELS, 1):
                if x <= args["x"] < x + w and y <= args["y"] < y + h:
                    hit = n
                    break
        self.actions.append((entered, hit))
        if hit is None or not 1 <= hit <= len(LABELS) or LABELS[hit - 1][1] == "AXStaticText":
            return ExecResult(cmd, error="unexpected or off-target input")
        self.active.symmetric_difference_update([hit])
        return ExecResult(cmd)


class Relay:
    """One local JSON-lines channel. Forward only messages to a text model."""
    name = "qwen"

    def __init__(self, case, trial):
        self.case = case
        self.trial = trial
        self.calls = 0

    async def stream(self, messages, *, images=(), max_tokens=600):
        self.calls += 1
        request = dict(task=self.case, trial=self.trial, max_tokens=max_tokens,
                       messages=[dict(role=m.role, content=m.content) for m in messages])
        print(json.dumps(request), flush=True)
        while True:
            # Give the native dispatcher time to work while the reply is streaming.
            line = await asyncio.to_thread(sys.stdin.readline)
            if not line:
                raise EOFError("The local relay closed before its final chunk.")
            chunk = json.loads(line)
            if "error" in chunk:
                raise RuntimeError("Local model error.")
            if chunk.get("text"):
                yield chunk["text"]
            if chunk.get("done") is True:
                return


async def run_case(case, delay_ms=0, provider=None, trial=1):
    """Measure entry to Brain.run through first dispatch. One planner turn only."""
    from freefall.brain.loop import Brain, BrainConfig
    from freefall.capture.ring import FrameRing
    from freefall.clock import SessionClock
    from freefall.decide.local import LocalDecider
    from freefall.elements import ElementStore
    from freefall.providers.fake import FakeProvider
    from freefall.safety.gate import SafetyGate
    from freefall.types import Frame

    goal, target = (CASES | PLANNER_CASES)[case]
    source = "scripted" if provider is None else "qwen"
    if provider is None:
        provider = FakeProvider(script=f'press #{target}\ndone "ok"\n',
                                chunk=256, first_token_s=delay_ms / 1000)
    elif delay_ms:
        raise ValueError("Artificial delay applies only to the scripted provider.")

    clock = SessionClock()
    frames = FrameRing()
    frames.push(Frame(b"", *SIZE, 0.0))
    elements = ElementStore()
    elements.receive({
        "table": "note", "frame_seq": 1, "frame": list(SIZE),
        "elements": [dict(n=n, role=role, title=t, x=x, y=y, w=w, h=h)
                     for n, (t, role, x, y, w, h) in enumerate(LABELS, 1)],
    })
    note = Note()
    decider = LocalDecider()
    brain = Brain(provider=provider, decider=decider, ring=frames, executor=note,
                  gate=SafetyGate(decider), clock=clock, printer=lambda line: None,
                  elements=elements, config=BrainConfig(max_turns=1, dry_run=True))
    try:
        start = time.perf_counter_ns()
        result = await brain.run(goal)
    finally:
        brain.tasks.close()
    if result.error:
        raise RuntimeError(f"Freefall run failed: {result.error}")
    ok = len(note.actions) == 1 and note.actions[0][1] == target and note.active == {target}
    elapsed = round((note.actions[0][0] - start) / 1000) if ok else ""
    return dict(project="freefall", task=case, provider=source, delay_ms=delay_ms,
                trial=trial, elapsed_us=elapsed, planner_calls=result.turns, ok=str(ok).lower())


async def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--freefall", required=True, type=Path, help=f"Freefall checkout at {REVISION}")
    parser.add_argument("--out", required=True, type=Path, help="CSV file to create")
    parser.add_argument("--mlx", action="store_true", help="Ask a local JSON-lines relay on stdin/stdout")
    parser.add_argument("--player", action="store_true", help="Run the separate music player evaluation with MLX")
    args = parser.parse_args()
    global CASES, PLANNER_CASES, LABELS, SIZE
    if args.player:
        if not args.mlx:
            parser.error("--player requires --mlx")
        fixture = json.loads(Path(__file__).with_name("player.json").read_text())
        LABELS = [tuple(row[k] for k in ("title", "role", "x", "y", "w", "h")) for row in fixture["labels"]]
        SIZE = fixture["width"], fixture["height"]
        CASES = {row["name"]: (row["goal"], row["id"]) for row in fixture["cases"]}
        PLANNER_CASES = {}
    load_freefall(args.freefall)
    warmups, samples = (2, 10) if args.mlx else (3, 30)
    cases = CASES | PLANNER_CASES if args.mlx else CASES
    cells = [(delay, case) for delay in ([0] if args.mlx else [0, 100]) for case in cases]
    rows = []
    with args.out.open("x", encoding="utf-8", newline="") as out:
        writer = csv.DictWriter(out, fieldnames=FIELDS, lineterminator="\n")
        writer.writeheader()
        for trial in range(1 - warmups, samples + 1):
            for delay, case in (cells if trial % 2 else cells[::-1]):
                provider = Relay(case, trial) if args.mlx else None
                row = await run_case(case, delay, provider, trial)
                if trial > 0:
                    writer.writerow(row)
                    out.flush()
                    rows.append(row)
    for delay, case in cells:
        values = sorted(r["elapsed_us"] for r in rows if r["task"] == case
                        and r["delay_ms"] == delay and r["ok"] == "true")
        print(case, delay, f"{len(values)}/{samples}", "median_us",
              statistics.median(values) if values else "-", "p95_us",
              values[math.ceil(0.95 * len(values)) - 1] if values else "-", file=sys.stderr)
    return int(any(row["ok"] != "true" for row in rows))


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
