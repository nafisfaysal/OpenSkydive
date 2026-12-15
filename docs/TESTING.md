# Testing OpenSkydive

Run these commands from the repository root with Xcode 26 or later.

```sh
./scripts/test.sh
./scripts/build.sh
./scripts/check-app.sh
```

The default suite checks parsing, Unicode input, cancellation, review, display coordinates, repeated actions, provider requests and malformed replies. Apple Vision reads a rendered practice note. Network provider tests use sample responses. Two model tests are opt-in.

The app check opens only the practice panel. It renames and stars the note, circles a control, stops a queued click and checks the settings and approval views. It does not send desktop input, record the display or use a microphone. To inspect panel layouts locally, pass `--save-panels` to the check script. It writes only the app’s own rendered views under the ignored `.build/ui-check` directory.

## Optional inference checks

After [installing the local models](GUIDE.md#local-models), run the MLX tests on Apple silicon. The packaged app check uses the same local runtime.

```sh
TEST_MLX=1 ./scripts/test.sh
./scripts/check-app.sh --dexter-test --qwen-test
```

The Qwen and Dexter test expects exactly one click on Star, a changed note and a second planning pass. It fails if the app silently falls back to the label instead of using Dexter.

To check the Apple planner on a Mac with Apple Intelligence available, run `TEST_NATIVE=1 ./scripts/test.sh`. The test asks the system model to locate a label in a synthetic scene. Inspect the skipped count if the service is unavailable.

## Manual checks

Use disposable data. Keep [Review](../SECURITY.md) enabled for input tests.

| Test | Expected result |
| --- | --- |
| Enable Screen Recording. In Guide, ask to circle a visible label. | The marker appears on the selected display. Clicks pass through it. |
| Enable Accessibility. In an empty TextEdit document, request a short phrase. | Cancel leaves the document alone. Allow once enters the phrase in the intended editor. |
| Change windows while review is pending. | The step stops if the active process or the tracked window changes. |
| Move the pointer during a long operation. Try Escape twice. | Work pauses or stops. Check for any input that already reached the app. |
| Enable dictation and speak a practice instruction. | A partial transcript appears, then the instruction runs once. Muting ends recognition. |
| Make a request with an enabled vision provider. | With non-sensitive content visible, the configured provider returns a step the app can validate. |

Live desktop input, microphone recognition and external services depend on the Mac and its permissions. A passing practice check covers only the isolated note.
