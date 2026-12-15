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

The Qwen and Dexter check forces both models and expects exactly one click on Star, a changed note and a second planning pass. It fails if the app silently falls back to the label. Separate tests check the shortcut with ambiguous labels, declined approval, stale state, custom instructions, restricted apps and Guide mode.

To check the Apple planner on a Mac with Apple Intelligence available, run `TEST_NATIVE=1 ./scripts/test.sh`. The test asks the system model to locate a label in a synthetic scene. Inspect the skipped count if the service is unavailable.

## Latency

We ran [this build](https://github.com/nafisfaysal/OpenSkydive/tree/6a7bc3193d85a55789f81d0a1af6a35d06480947) on an M4 Pro with 48 GB of memory, macOS 26.6.2 and Fast pace. Each successful trial had to star the Practice note exactly once. The endpoint is a change in the note’s state. Rendering, human approval and other apps can add time.

### Speech replay

We played synthetic US English speech through Apple’s installed SpeechTranscriber in 20 ms blocks at normal speed. Each of ten test processes ran all three cases on fresh notes. All [30 trials](benchmarks/speech.csv) succeeded. The polite request must match an exact label without calling a planner.

| Request | Listening mode | Start | Median to acceptance | Median to change | Range to change |
| --- | --- | --- | ---: | ---: | ---: |
| Click Star | Hold to talk | Simulated release | 40 ms | 104.5 ms | 99–168 ms |
| Click Star | Continuous | Last voiced audio | 704.5 ms | 767 ms | 765–772 ms |
| Could you click the Star button? | Continuous | Last voiced audio | 835.5 ms | 901 ms | 894–904 ms |

The hold test calls the release handler at the end of the audio file, 19–23 ms after the last voiced audio. The CSV measures acceptance and change from release for the hold row and from the last voiced audio for both continuous rows. These tests use built-in labels. They exclude microphone startup, physical recording, keyboard delivery, screen capture, OCR and model planning.

On macOS 26 with the US English speech asset and Samantha voice installed, run the following command once for each set of three trials. The test skips if those assets are unavailable. It never requests microphone access.

```sh
TEST_SPEECH=1 ./scripts/test.sh --filter SpokenPracticeTests
```

### Text to first change

The timer starts when the agent receives text. **First change** ends when the Practice note becomes starred. **Completion** includes any subsequent planning and result check. The test uses three requests.

- **Direct** uses “Click Star” with the note’s built-in labels or Apple Vision OCR.
- **Polite** uses “Could you click the Star button?” with Vision OCR on a 928 × 268 rendering. A named click finishes after one action. With shortcuts on, the label must resolve without either model.
- **Favorite** uses “Please mark this note as a favorite using the Star button.” with the note’s built-in labels. Qwen must plan and check the result with shortcuts on and off. With shortcuts on, the match must avoid Dexter. The Qwen-only control disables Dexter entirely.

| Path | Warm trials | Median to first change | Median to completion |
| --- | ---: | ---: | ---: |
| Direct command · known labels | 30 | 65 ms | 65 ms |
| Direct command · Vision | 30 | 89 ms | 89 ms |
| Polite request · Vision · shortcuts off | 10 | 2.66 s | 2.66 s |
| Polite request · Vision · shortcuts on | 10 | 87 ms | 87 ms |
| Favorite request · known labels · Qwen only | 10 | 858 ms | 1.90 s |
| Favorite request · known labels · shortcuts off | 10 | 2.99 s | 3.96 s |
| Favorite request · known labels · shortcuts on | 10 | 834 ms | 1.96 s |

All [110 warm trials](benchmarks/targeting.csv) produced the expected model calls and starred the note exactly once. The harness created a fresh note for each run and reversed the order on alternate runs. The first combined run took 12.32 seconds to change the note with both model processes starting cold. Trial zero is excluded from all warm medians.

Qwen and Dexter were enabled in both halves of each pair. With shortcuts off, Dexter returned a point outside the text on all ten polite requests. OpenSkydive then used the uniquely requested label. With shortcuts on, it went straight to that label. In the CSV, `exact` counts label matches, including fallbacks, and `passes` counts Dexter predictions.

The benchmark excludes the microphone, live desktop capture, human approval and speculative planning. Timings for other tasks will vary.

```sh
mkdir -p .build
STUDY=1 TEST_MLX=1 ./scripts/test.sh --filter LatencyStudy > .build/latency.log
python3 scripts/summarize-latency.py .build/latency.log .build/latency.csv
```

Omit `TEST_MLX=1` for direct and OCR trials only. Set `SAMPLES` to change the number of warm pairs. The script also reports the median of the paired differences. The README compares the two medians for each request. The CSV includes all trials and times in milliseconds. Use `change` for the first note change and `total` for completion. In the app, [Activity](GUIDE.md#reading-your-timings) separates proposal, dispatch, action return and review wait.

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
