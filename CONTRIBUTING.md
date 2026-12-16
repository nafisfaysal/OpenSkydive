# Contributing

See the [open tasks](README.md#roadmap-and-help-wanted). A report from one Mac can help, even without code changes.

## Share a test result

Use the [Practice planner check](docs/GUIDE.md#check-a-planner) or [manual checks](docs/TESTING.md#manual-checks) with invented text. [Search existing issues](https://github.com/nafisfaysal/OpenSkydive/issues) and add a comment or [open an issue](https://github.com/nafisfaysal/OpenSkydive/issues/new). Include what you expected, what happened, the steps to reproduce it, the commit, macOS version, chip, memory, planner, model ID and any relevant settings. For timings, say when the clock started and stopped, how many times you tried and which attempts failed. Separate cold starts from warm runs.

Leave out keys, request payloads, private text and desktop captures. The [offline tests](docs/TESTING.md#model-providers) do not need a paid account.

## Submit a change

1. Use Xcode 26 or newer. Run `./scripts/test.sh` before changing anything.
2. Keep the decision loop in `Agent.swift`. A new planner implements `Planning` and returns one typed `Step`. A new input surface implements `Desktop`. Keep provider code separate from input dispatch.
3. Add a deterministic test with an invented scene. Verify Guide, a declined action, cancellation during prediction, malformed model output and a changed target. Use synthetic data for examples.
4. Format with `xcrun swift-format format --configuration .swift-format --in-place --recursive Sources Tests`. Build using `./scripts/build.sh`, then run `./scripts/check-app.sh`.
5. Explain the behavior change and any new permissions or data flow. Keep model downloads, credentials, captures, local history and build products out of version control.

## Add a model provider

If a model already works through one of the [supported APIs](README.md#cloud-models-and-api-keys), try its model ID in Settings first. A different API needs a Swift adapter. The app does not load arbitrary API endpoints from the model field.

1. Add the choice to [`Engine`](Sources/OpenSkydive/Domain.swift). Define its display name, image support and model default. Give each cloud provider its own environment variable and model preference key.
2. Update [the model settings](Sources/OpenSkydive/Preferences.swift) and [session handling](Sources/OpenSkydive/Session.swift). Keep credentials separate and in memory. Confirm that changing providers, keys or models revokes consent. Keep partial speech drafts local.
3. In [`Planning.swift`](Sources/OpenSkydive/Planning.swift), build the provider request and map one completed response to one validated `Step`. Use the shared schema for vision requests. Reject refusals, incomplete replies and unexpected actions. Leave approval and input dispatch to the agent.
4. Use invented requests in [ProviderTests](Tests/OpenSkydiveTests/ProviderTests.swift). Check the destination, authentication header, payload, image and response format. Exercise success and failure through [the offline transport](Tests/OpenSkydiveTests/CloudTransportTests.swift) and check consent in [CloudSessionTests](Tests/OpenSkydiveTests/CloudSessionTests.swift).
5. Update [the provider guide](docs/GUIDE.md#vision-providers), [data flow](SECURITY.md#data-flow) and the [Practice UI check](Sources/OpenSkydive/WindowController.swift). Explain what information leaves the device and which tests, if any, used a live service.

## Preview the landing page

The [site](site/) uses plain HTML, CSS and JavaScript. From the repository root, run `python3 scripts/check-site.py` to check paths, IDs and the benchmark figures against the recorded CSVs. Run `python3 -m http.server 8000 --bind 127.0.0.1 --directory site` and open [localhost](http://127.0.0.1:8000/). Try both outcomes of the Finder walkthrough, the Practice commands, video playback, setup dialogs and keyboard navigation at phone and desktop widths.

The site serves its fonts, logos and demo locally. Inter and Instrument Serif use the SIL Open Font License. Provider logos come from [Lobe Icons](https://github.com/lobehub/lobe-icons) under the MIT license. Keep the notices in `site/assets` with the files. The alpine backdrop and parachute are generated artwork. The silent video uses the app’s [Practice recording](docs/previews/practice.gif).

Maintainers publish the tested `site/` directory to GitHub Pages from a clean, up-to-date main checkout with `git subtree push --prefix=site origin gh-pages`.
