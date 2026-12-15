# How quickly does a request reach the right control?

We compared the first action from OpenSkydive and [Freefall at 73a42cc](https://github.com/walidboulanouar/freefall/tree/73a42ccf248f223d8be67164eee7735c5767de99) on an Apple M4 Pro with 48 GB of memory and macOS 26.6.2. Both received the same text requests and the same controls with their labels, roles and positions. Both used the same local Qwen weights when they needed inference.

The clock starts with the **text and control list ready** and stops when the virtual executor receives the first input. A hit requires exactly one input on the intended control in the first turn. A wrong target, extra input, question or missing action counts as a miss. Timings below are medians of correct trials only. A dash means no correct trials.

We ran each request ten times after two warm-up rounds. Repeats show timing variation. There are **12 distinct requests**. Neither app saw a real desktop, used a mic, moved a mouse or contacted a hosted model.

## Music player

We set aside [this second screen](player.json) and its requests until after tuning the OpenSkydive prompt. Each screen starts from the same state on every trial. This is a small check of how well the changes carried over.

| Request | Expected | OpenSkydive | Freefall |
| --- | --- | ---: | ---: |
| Click Repeat | Repeat | 10/10 · 0.14 ms | 10/10 · 737 ms |
| Click Previous | Previous | 10/10 · 0.15 ms | 10/10 · 699 ms |
| Could you click the Mute button? | Mute | 10/10 · 0.25 ms | 10/10 · 714 ms |
| Can you please click Shuffle? | Shuffle | 10/10 · 0.25 ms | 10/10 · 781 ms |
| Skip ahead to the following song. | Next | 10/10 · 353 ms | 0/10 · — |
| Start the music. | Play | 10/10 · 341 ms | 10/10 · 605 ms |

[OpenSkydive trials](results/openskydive-player.csv) · [Freefall trials](results/freefall-player.csv)

## Practice note

These six requests informed OpenSkydive's prompt and control-role changes. Treat them as development examples. We did not tune Freefall.

| Request | Expected | OpenSkydive | Freefall |
| --- | --- | ---: | ---: |
| Click Color | Color | 10/10 · 0.18 ms | 10/10 · 715 ms |
| Could you click the Title field? | Title | 10/10 · 0.40 ms | 10/10 · 692 ms |
| Please mark this note as a favorite using the Star button. | Star | 10/10 · 454 ms | 10/10 · 679 ms |
| Select the field where I can rename this note. | Title | 10/10 · 511 ms | 10/10 · 575 ms |
| Change the note background from peach to blue. | Color | 10/10 · 508 ms | 0/10 · — |
| Add this note to my favorites. | Star | 10/10 · 529 ms | 0/10 · — |

[OpenSkydive trials](results/openskydive-note.csv) · [Freefall trials](results/freefall-note.csv)

## What the numbers mean

- **Shortcuts matter.** OpenSkydive matched six requests directly without a planner. The sub-millisecond rows measure a lookup and dispatch with labels already available. Screen capture, OCR, speech, app response, pointer travel and confirmation all take extra time.
- **The model matters too.** For “Start the music” both systems called Qwen. OpenSkydive generated one short JSON action. Freefall streamed a line-oriented command through its own parser and decision loop. Prompt length, output format, runtime overhead and machine load all affect these times.
- **Scope is narrow.** These are two synthetic, English-language screens with six visible labels each. They favor short commands and unambiguous labels. The test does not measure task completion, selection from raw images, background control, Live mode, interruptions or paid services. It cannot rank agents across macOS.

## Method

The [Swift test](../Tests/OpenSkydiveTests/RoutingStudy.swift) runs the app's agent in Practice with **Prefer exact labels** enabled and Dexter off. It stops at entry to `Desktop.perform` and checks that the click falls inside the target. Qwen gets OpenSkydive's normal label prompt, including the app name and control roles. There is no Accessibility lookup in the timed path.

The [Freefall adapter](freefall_dispatch.py) checks the source digest before loading 19 modules. It calls [Brain.run](https://github.com/walidboulanouar/freefall/blob/73a42ccf248f223d8be67164eee7735c5767de99/src/freefall/brain/loop.py#L669) in dry-run mode with the local decider, safety gate, synthetic Accessibility table, empty image and virtual executor. It accepts a matching element press, a single left click inside the control or a focus request on the Title field. The first dispatch is timestamped immediately, even when generation continues. Extra input during that turn invalidates the trial.

Each system uses its own prompt and action format. OpenSkydive uses its bundled MLX bridge. A [text relay](qwen_stream.py) feeds the same local model to Freefall's streaming interface. The model sees only the prompt messages. We used [Qwen3 4B Instruct 2507, 4-bit](https://huggingface.co/mlx-community/Qwen3-4B-Instruct-2507-4bit/tree/50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b), MLX 0.32.5 and MLX LM 0.32.2, greedy decoding, 440 tokens maximum and cached system prefixes. Each app ran separately with a fresh virtual scene per trial, reversing request order on alternating rounds.

### Scripted control

We also substituted a known correct response on the first three note requests. Each app ran 30 trials per request with 0 and 100 ms of requested planner delay, after three warm-ups. Both passed all 180 trials. At 100 ms of added delay, both agents called the planner for the Star request. Freefall reached dispatch in 101.65 ms and OpenSkydive in 103.52 ms. OpenSkydive skipped the planner for Color and Title. The artificial delay is unrelated to real inference speed.

[OpenSkydive control](results/openskydive-control.csv) · [Freefall control](results/freefall-control.csv)

## Reproduce the comparison

To check the published samples, run `python3 benchmarks/summarize.py benchmarks/results/*.csv` from the repository root. The script checks trial completeness and reports correct counts, calls and medians. CSV times are in microseconds. A miss has an empty time.

To run new trials, use an Apple silicon Mac, Xcode 26+, Python 3.11+ and the [local Qwen runtime](../docs/GUIDE.md#local-models). The Qwen setup downloads weights once. The comparison itself runs locally. Run one command at a time and keep the same hardware and power settings throughout.

```sh
tmp=$(mktemp -d)
git clone https://github.com/walidboulanouar/freefall.git "$tmp/freefall"
git -C "$tmp/freefall" checkout --detach 73a42ccf248f223d8be67164eee7735c5767de99

for mode in qwen player 1; do
  ROUTING_STUDY="$mode" ./scripts/test.sh --filter RoutingStudy > "$tmp/$mode.log"
  sed -n 's/^ROUTING //p' "$tmp/$mode.log" > "$tmp/opensky-$mode.csv"
done
```

For Freefall, the following shell function connects its isolated Python process to the local MLX relay. The second argument selects the player screen. The adapter exits with status 1 if any request misses and keeps all recorded rows. Check the printed counts before continuing. Use a fresh temporary directory for each run.

```sh
run_freefall_study() {
  name="$1"
  shift
  mkfifo -m 600 "$tmp/$name-in" "$tmp/$name-out"
  env -i "$(command -v python3)" -I -S -B benchmarks/freefall_dispatch.py \
    --freefall "$tmp/freefall" --out "$tmp/ff-$name.csv" --mlx "$@" \
    > "$tmp/$name-in" < "$tmp/$name-out" &
  brain=$!
  .runtime/qwen/bin/python -I -B benchmarks/qwen_stream.py \
    < "$tmp/$name-in" > "$tmp/$name-out"
  wait "$brain"
}

run_freefall_study note
run_freefall_study player --player
env -i "$(command -v python3)" -I -S -B benchmarks/freefall_dispatch.py \
  --freefall "$tmp/freefall" --out "$tmp/ff-control.csv"
python3 benchmarks/summarize.py "$tmp"/*.csv
```

See [Practice latency](../docs/TESTING.md#latency) for separate tests that include a visible change to the sample note.
