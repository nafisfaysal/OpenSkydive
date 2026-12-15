# Contributing

1. Use Xcode 26 or newer. Run `./scripts/test.sh` before changing anything.
2. Keep the decision loop in `Agent.swift`. A new planner implements `Planning` and returns one typed `Step`. A new input surface implements `Desktop`. Keep provider code separate from input dispatch.
3. Add a deterministic test with an invented scene. Verify Guide, a declined action, cancellation during prediction, malformed model output and a changed target. Use synthetic data for examples.
4. Format with `xcrun swift-format format --configuration .swift-format --in-place --recursive Sources Tests`. Build using `./scripts/build.sh`, then run `./scripts/check-app.sh`.
5. Explain the behavior change and any new permissions or data flow. Keep model downloads, credentials, captures, local history and build products out of version control.

Good first contributions include language-aware command parsing, more keyboard layouts, testing with assistive technology, and a reproducible task set measuring target accuracy, response time and interruption latency.
