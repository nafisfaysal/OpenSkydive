# Testing OpenSkydive

Run these commands from the repository root with Xcode 26 or later.

```sh
./scripts/test.sh
./scripts/build.sh
./scripts/check-app.sh
```

The default suite checks parsing, Unicode input, cancellation, review, display coordinates, repeated actions, provider requests and malformed replies. Apple Vision reads a rendered practice note. Network provider tests use sample responses. Speech replay, timing and local model inference are opt-in. The default tests use synthetic audio blocks, mock recognition and fake display frames to exercise interruption, revised text, stale plans and capture shutdown.

The app check renders the panel offscreen. It checks the idle orb, compact listening, thinking and working controls, long instructions, mock voice levels, settings and approval prompts. It also renames and stars the practice note, circles a control, draws an arrow and stops a queued click. It does not send desktop input, record the display or use a microphone.

Use `./scripts/check-app.sh --dark` to check dark mode. Add `--save-panels` to save the app’s own views in the ignored `.build/ui-check` directory. Saved images use a solid background so you can inspect the layout without capturing the desktop behind the glass.

## Optional inference checks

After [installing the local models](GUIDE.md#local-models), run the MLX tests on Apple silicon. The packaged app check uses the same local runtime.

```sh
TEST_MLX=1 ./scripts/test.sh
./scripts/check-app.sh --dexter-test --qwen-test
```

The Qwen and Dexter test expects exactly one click on Star, a changed note and a second planning pass. It fails if the app silently falls back to the label instead of using Dexter.

To check the Apple planner on a Mac with Apple Intelligence available, run `TEST_NATIVE=1 ./scripts/test.sh`. The test asks the system model to locate a label in a synthetic scene. Inspect the skipped count if the service is unavailable.

## Latency

These are practice-note measurements on one M4 Pro with 48 GB of memory, macOS 26.6.2 and Fast pace. Each successful trial had to star the note exactly once. The endpoint is a change in the note’s state. Rendering, human approval and other apps can add time.

### Speech replay

The test sends the same synthetic US English “Click Star” through Apple’s installed SpeechTranscriber in 20 ms blocks at normal speed. It runs the direct command on the note. Each of ten paired runs used a fresh test process. All 20 commands succeeded.

| Listening mode | Start of measurement | Median to acceptance | Median to note change | Range to change |
| --- | --- | ---: | ---: | ---: |
| Continuous | Last voiced audio | 700 ms | 761 ms | 743–766 ms |
| Hold to talk | Simulated release | 30 ms | 94 ms | 85–101 ms |

Release happened 19–23 ms after the last voiced audio. The hold test calls the release handler when the audio file ends. Both tests exclude microphone startup, physical recording, keyboard delivery, screen capture, OCR and model planning. These figures describe a single short utterance. They cannot establish latency for live desktop tasks.

On macOS 26 with the US English speech asset and Samantha voice installed, run the following command. The test skips if those assets are unavailable. It never requests microphone access.

```sh
TEST_SPEECH=1 ./scripts/test.sh --filter SpokenPracticeTests
```

### Text to first change

The benchmark starts as the agent accepts a text request. Direct commands use “Click Star”. Planner trials ask the model to mark the note as a favorite using the Star button. The OCR path renders a 928 × 268 image of the note and reads it with Apple Vision. Qwen uses the note’s known labels. Dexter also sees the rendered note.

| Path | Warm trials | Median to first change | Median to completion |
| --- | ---: | ---: | ---: |
| Direct command with known labels | 30 | 65 ms | 65 ms |
| Direct command with OCR | 30 | 81 ms | 81 ms |
| Qwen with known labels | 10 | 575 ms | 1.42 s |
| Qwen with Dexter | 10 | 1.91 s | 2.80 s |

All 80 warm trials succeeded. The first combined run took 7.71 seconds to change the note with both model processes starting cold. Trial zero is excluded from warm medians. The two planner paths alternate order. Completion includes the model’s follow-up check. These tests run without the microphone or a speculative plan.

```sh
mkdir -p .build
STUDY=1 TEST_MLX=1 ./scripts/test.sh --filter LatencyStudy > .build/latency.log
python3 scripts/summarize-latency.py .build/latency.log .build/latency.csv
```

Omit `TEST_MLX=1` for direct and OCR trials only. Set `SAMPLES` to change the number of warm planner trials. The CSV includes all trials and times in milliseconds. Use `change` for the first note change and `total` for completion. In the app, [Activity](GUIDE.md#reading-your-timings) separates proposal, dispatch, action return and review wait.

## Manual checks

Use disposable data. Keep [Review](../SECURITY.md) enabled for input tests.

| Test | Expected result |
| --- | --- |
| Collapse and expand with Shift + Command + M while the desktop panel has focus. | Your draft survives and the orb alone takes up space. Expanding near an edge keeps the controls on screen. |
| In Practice, enable Require “Canopy” and listen continuously in English. Say “Click Star”, then “Canopy, click Star”. | Only the second request stars the note. “Stop” ends listening without the name. |
| Enable Screen Recording. In Guide, ask to circle a visible label. | The marker appears on the selected display. Clicks pass through it. |
| Enable Accessibility. In an empty TextEdit document, request a short phrase. | Cancel leaves the document alone. Allow once enters the phrase in the intended editor. |
| Change windows while review is pending. | The step stops if the active process or the tracked window changes. |
| Move the pointer during a long operation. Try Escape twice. | Work pauses or stops. Check for any input that already reached the app. |
| Enable dictation and speak a practice instruction. | A partial transcript appears, then the instruction runs once. Muting ends recognition. |
| Hold Control + Option + V in Practice. Pause during a sentence and then release. | Nothing runs while you are holding the keys. A confirmed sentence runs once on release. |
| In Review, start a new spoken instruction while an approval is pending. | The original approval disappears. A later approval can apply only to the new task. |
| Enable screen preparation with a disposable window open. Start the microphone, then switch apps. | The header shows Mic + screen while preparing. Switching apps stops the live session. |
| Make a request with an enabled vision provider. | With non-sensitive content visible, the configured provider returns a step the app can validate. |

Live desktop input, microphone recognition and external services depend on the Mac and its permissions. A passing practice check covers only the isolated note.
