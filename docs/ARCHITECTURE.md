# How OpenSkydive works

OpenSkydive is a [Swift package](../Package.swift) with one macOS executable. The menu bar app owns the microphone, display stream, approval prompt and desktop input. Planners return a proposed `Step`. Swift decides whether to show it, ask for approval, execute it or stop.

[Trace a click](#trace-a-click) · [Local inference](#local-model-pair) · [Speech](#during-speech) · [Data flow](../SECURITY.md#data-flow) · [Tests](TESTING.md)

## Architecture

[`Agent.run`](../Sources/OpenSkydive/Agent.swift) coordinates four responsibilities. The `Desktop` interface lets Practice and the live Mac share one loop. `Planning` proposes a step, `Targeting` can refine the position and `Safety` applies the current mode.

```mermaid
flowchart TB
    UI("SwiftUI panel · AppKit") -->|Typed request| S("Session")
    V("Apple Speech") -->|Confirmed text| S
    S -->|Start or cancel| A("Agent.run")
    A -->|Observe and act| D("Desktop")
    A -->|Propose a step| P("Planning")
    A -->|Locate a target| T("Targeting")
    A -->|Check an action| G("Safety")
    D --> D1("MacDesktop<br/>or PracticeBoard")
    P --> P1("Local or cloud<br/>planner")
    T --> T1("Optional Dexter<br/>on this Mac")
    G --> G1("Mode rules<br/>and approval")
    classDef app fill:#0d3542,color:#f1fffa,stroke:#0d3542,stroke-width:1px
    classDef component fill:#cef5e8,color:#0a433a,stroke:#68b99d,stroke-width:1px
    classDef endpoint fill:#ecf2fa,color:#1a3954,stroke:#94aec9,stroke-width:1px
    class S,A app
    class D,P,T,G component
    class UI,V,D1,P1,T1,G1 endpoint
```

The arrows show which parts of the app call one another. A direct command can skip planning, and only some actions need visual targeting. Optional [preparation during speech](#during-speech) can start local work earlier. Only the active session can commit the next step.

### Where inference runs

| Component | Process and interface | What crosses the boundary |
| --- | --- | --- |
| Direct commands | [Swift parser](../Sources/OpenSkydive/Commands.swift) and [label matching](../Sources/OpenSkydive/ExactLabel.swift) | A resolved command can skip planner inference. |
| Apple Intelligence | [Foundation Models](../Sources/OpenSkydive/Planning.swift) on a supported Mac | Text, recent context and visible labels. |
| Qwen and Dexter | [Private pipes](../Sources/OpenSkydive/ModelProcess.swift) to separate local [Qwen](../Resources/qwen_bridge.py) and [Dexter](../Resources/dexter_bridge.py) Python workers | Qwen reads text and label metadata. Dexter receives the requested target, frames and initial pointer location. |
| Ollama | [Local HTTP](../Sources/OpenSkydive/Planning.swift) on port 11434 | A JPEG, task, labels and context. The local server controls further processing. |
| OpenAI, Claude or Gemini | [Provider-specific HTTPS requests](../Sources/OpenSkydive/Planning.swift) after [session consent](../Sources/OpenSkydive/Session.swift) | A JPEG of the selected display or Practice note, the confirmed request, preferences, labels and context. Audio stays local. |

## Trace a click

Take `Click Downloads` in Finder with one visible Downloads label, **Prefer exact labels** enabled and **Review** selected.

1. [`Session`](../Sources/OpenSkydive/Session.swift) accepts typed text or a confirmed transcript. [`Command.parse`](../Sources/OpenSkydive/Commands.swift) recognizes the click and the target name.
2. [`Agent.run`](../Sources/OpenSkydive/Agent.swift) asks [`MacDesktop`](../Sources/OpenSkydive/MacDesktop.swift) for an observation. [`Pixels.read`](../Sources/OpenSkydive/Screen.swift) converts Vision rectangles into display coordinates. A label ID identifies a target in that observation.
3. [`ExactLabel`](../Sources/OpenSkydive/ExactLabel.swift) finds a unique match. This path skips both the planner and Dexter. [`Step.resolved`](../Sources/OpenSkydive/Domain.swift) binds the click to the target in that scene.
4. [`Safety.needsReview`](../Sources/OpenSkydive/Safety.swift) requires approval. [`ReviewCard`](../Sources/OpenSkydive/PanelDetails.swift) shows the action. Cancel ends the request. **Allow once** applies only to that action.
5. [`MacDesktop.perform`](../Sources/OpenSkydive/MacDesktop.swift) checks the active process, display, available window information and [pixels near the target](../Sources/OpenSkydive/DisplaySession.swift). If a check fails, the click stops. A successful dispatch tells us that OpenSkydive sent the input. Finder may still be updating.

### Try the same loop without desktop access

Use **Practice** and type `Click Star`. The [Practice adapter](../Sources/OpenSkydive/Practice.swift) provides the sample note’s labels and updates its own state. It skips desktop approval and never posts input to another app.

For a request that needs planning, [the local model test](../Tests/OpenSkydiveTests/ModelTests.swift) asks Qwen to mark the note as a favorite. With the shortcut disabled, Dexter locates Star, the note changes once and Qwen sees the updated state. The [paired timing tests](../Tests/OpenSkydiveTests/LatencyStudy.swift) compare that route with the shortcut enabled.

## Interface

AppKit hosts a nonactivating SwiftUI panel. The separate transparent overlay ignores mouse events.

[`Canopy.swift`](../Sources/OpenSkydive/Canopy.swift) uses the session’s listening, task and step states to switch between the full panel, an idle orb and a compact control. [`WindowController.swift`](../Sources/OpenSkydive/WindowController.swift) resizes the actual panel around its top center and checks review targets again after resizing. The orb shares the existing microphone level history. It keeps a fixed hit area and stops animating when idle or when Reduce Motion is on.

[`AnnotationLayout.swift`](../Sources/OpenSkydive/AnnotationLayout.swift) translates global targets into local display coordinates. [`Overlay.swift`](../Sources/OpenSkydive/Overlay.swift) draws rings, arrows and labels and looks for space around the active panel, the menu bar, the Dock and earlier marks. The practice note uses the same drawing code. Its planner receives the note without these marks.

## From request to action

1. [`Session.swift`](../Sources/OpenSkydive/Session.swift) owns the current request, settings, approval continuation, voice state and in-memory history. Each run has an identity. A replacement revokes the old identity and cancels outstanding work.
2. [`Commands.swift`](../Sources/OpenSkydive/Commands.swift) recognizes explicit English commands. An unrecognized sequence goes to a planner as a whole. [`Voice.swift`](../Sources/OpenSkydive/Voice.swift) displays interim text and submits a whole confirmed instruction after an acoustic pause or hold release. Speech onset can revoke an outstanding task before the next words arrive.
3. [`Screen.swift`](../Sources/OpenSkydive/Screen.swift) uses ScreenCaptureKit for the display containing the panel, excludes this app and requests up to six updates per second. New frames replace older ones. A recent preceding frame is available for Dexter. Vision converts recognized labels to Quartz coordinates. A direct keyboard command needs no screen frame.
4. [`Planning.swift`](../Sources/OpenSkydive/Planning.swift) presents recent turns, actions already taken, current labels and user preferences. Apple and Qwen work with text. Vision providers also get one JPEG per planning step. The cloud adapters use [OpenAI Responses](https://developers.openai.com/api/docs/guides/structured-outputs), [Anthropic Messages](https://platform.claude.com/docs/en/build-with-claude/structured-outputs) and [Gemini generateContent](https://aistudio.google.com/api-reference/generate-content/generate-content). Ollama uses its local chat API. Each adapter requests the same action schema. Swift checks the provider’s finish status and validates the action fields before dispatch. The HTTP client rejects redirects and stops reading at 2 MB.
5. [`Agent.swift`](../Sources/OpenSkydive/Agent.swift) requests one action per observation. [`Domain.swift`](../Sources/OpenSkydive/Domain.swift) resolves a positive screen label ID or normalized coordinates from 0 to 1000 against the captured display. [`Safety.swift`](../Sources/OpenSkydive/Safety.swift) enforces the chosen mode in native code. Review is the default.
6. [`MacDesktop.swift`](../Sources/OpenSkydive/MacDesktop.swift) checks cancellation, foreground process, display, available Accessibility focus information and image patches near pointer targets. It dispatches only supported operations. The practice adapter in [`Practice.swift`](../Sources/OpenSkydive/Practice.swift) instead targets a self-contained note. A changed target, repeated planner action or step limit stops the run.

### Exact labels

[`ExactLabel.swift`](../Sources/OpenSkydive/ExactLabel.swift) recognizes short, single-target English requests and checks the current observation. It uses broad search keys to detect collisions and only accepts a unique spelling after normalizing case and whitespace. It rejects duplicate IDs and invalid locations. It avoids shortcuts when Vision reaches the label count limit. A complete polite request with custom instructions still goes through the planner.

For multi-step work, a model can select a target ID. To skip Dexter, the ID must match a control named in the request, without competing coordinates. A nonempty model explanation must also agree. Each step still passes through the usual review and desktop checks. For a polite, single-click request with a matching ID, OpenSkydive finishes after dispatch. If Dexter replaces that ID with a point on another label, the task stops before approval. An unlabeled point can fall back to the uniquely requested text, even when shortcuts are off.

## During speech

[`SpeechSource.swift`](../Sources/OpenSkydive/SpeechSource.swift) uses the installed locale with SpeechAnalyzer and SpeechTranscriber on macOS 26 when available. The fallback requires on-device recognition through SFSpeechRecognizer. One mic tap feeds a bounded queue. New results replace overlapping interim ranges. Cancelled recognizers lose their callbacks.

[`SpeechBoundary.swift`](../Sources/OpenSkydive/SpeechBoundary.swift) measures energy in 10 ms windows using a local noise estimate. It looks for 40 ms of sustained sound and 120 ms of trailing quiet. In continuous mode, quiet must reach 320 ms for a simple command, 480 ms for a chain, 650 ms for free-form speech or 950 ms for dictation. The words must also stabilize and reach a final recognition result. These are heuristic thresholds. A long pause or noise can still split a sentence. Hold release bypasses the silence wait and drains recognition.

[`SpeechIntent.swift`](../Sources/OpenSkydive/SpeechIntent.swift) checks continuous speech locally, both as the words arrive and when recognition confirms the phrase. The optional Canopy prefix is stripped before command timing and planning. English phrases also pass through a rule-based request filter. An ignored revision discards the current draft. An earlier partial can already have started local preparation. Typing and hold to talk bypass this filter. The independent stop and interruption paths stay active.

[`LivePreparation.swift`](../Sources/OpenSkydive/LivePreparation.swift) can start local workers with synthetic examples. Optional display preparation keeps a ScreenCaptureKit feed open while listening. [`DisplaySession.swift`](../Sources/OpenSkydive/DisplaySession.swift) shares local OCR only for the identical immutable frame. An observation keeps its own original image for target validation. A confirmed task can borrow the feed until it finishes.

After 220 ms of unchanged text, [`LocalDraft.swift`](../Sources/OpenSkydive/LocalDraft.swift) can plan one step from labels using Apple Intelligence or Qwen. Qwen also waits for an acoustic pause to avoid restarting the Python worker on each new word. The draft has no route to action dispatch. The first committed step requires a fresh observation, matching text, history, settings, process, focus, labels and frame. A mismatch discards the draft. A frame change while awaiting a matched draft stops the step. The ordinary validation and review rules still apply. Ollama and all three cloud adapters receive only confirmed requests.

[`Latency.swift`](../Sources/OpenSkydive/Latency.swift) measures time with the monotonic system uptime clock. It records endpoint delay, the first proposal and dispatch, action return, per-step phases and total time. The [test procedure](TESTING.md#latency) separates practice state changes from dispatch and human review.

## Local model pair

[`ModelProcess.swift`](../Sources/OpenSkydive/ModelProcess.swift) starts one process per model on demand. Requests travel through private pipes as newline-delimited JSON. The bridges receive a limited environment, run Python in isolated mode, disable Hugging Face network resolution and use pinned local snapshots. They have no listening network port. Stop cancels pending inference. While listening with warm-up enabled, the app requests a status every two minutes. Idle workers expire after three minutes without requests.

**Qwen** receives numbered, quoted labels and normalized coordinates. The current user request comes last. For a live desktop, [`ControlRoles.swift`](../Sources/OpenSkydive/ControlRoles.swift) can add a role such as button or text field at the center of an existing label. It checks the owning process and stops starting lookups after 24 labels or 45 ms. An in-flight lookup can take longer. If Accessibility is unavailable or the role is unknown, the label still works without it. Practice supplies its own roles.

Qwen replies with a single JSON key such as `{"click":17}` or `{"done":"The note is starred."}`. The bridge rejects duplicate or extra keys. Swift checks the operation, argument type and target ID against the observation before any visual refinement. Only the fixed system prefix is eligible for caching. Shorter replies reduce the number of tokens the local model has to generate for a click. [See the dispatch comparison](../benchmarks/README.md).

**Dexter** receives a short label, the available frames and initial pointer location. The bridge fits the image into a supported grid, preserves aspect ratio, tracks padding and runs up to six local predictions. It uses a simulated cursor history with the upstream MLX runner. The first proposed press is mapped back to the original display. The agent chooses the requested input type. For example, a guide instruction can draw a circle at the point without clicking. A direct drag resolves both endpoints and Swift performs the drag. If prediction fails for a single explicit name, a unique exact label can be used. The bridge itself never posts input.

This is a target-selection integration of [Dexter](https://github.com/Steelman-Labs/dexter). Continuous replay of model-generated mouse trajectories, including gesture timing, is outside this version. Screen changes during planning can invalidate a proposed target.

## When the screen changes

New instructions cancel the old task. Screen changes alone do not interrupt a model call. The app checks the area around a proposed click, but a change elsewhere can affect which item the user intends. For example, a second report can appear while a planner is selecting the newest one. The first report can still be in the same position. Cancel and repeat the request if the list changes during review.

## Scope compared with Skydive

[OpenAI describes](https://openai.com/index/meet-skydive/) streaming audio and desktop video to a specialized inference stack. OpenSkydive uses local dictation, a bounded capture stream and discrete model calls. The models see observations when a step is planned. It supports a single display per task, a shared pointer, adjustable motion speed, three annotation colors, a choice of shortcuts, and short-lived task context. There is no shared ChatGPT account, usage plan, private model endpoint or equivalent safety stack. No performance parity is claimed.

The current default of 12 steps can be adjusted between 1 and 24. Assist automates only scrolling, pointer movement, explicit app launches and a small set of navigational keys. Clicks, drags and typing require confirmation on the desktop even in Assist. In Guide, proposals to change the desktop are converted to explanations or visual marks.
