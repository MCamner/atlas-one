---
name: verifier-atlas-one
description: Verify Atlas One prompt routing and UI changes in a real browser with isolated storage, including desktop/mobile and offline backend states. Use when prompt output, mode selection, exports or Core-panel presentation needs runtime proof. Not for test suites, deployment, live model execution or whole-stack health checks.
---

# Verify Atlas One runtime

## Evals

### Should trigger

* "verify that the new mode generates the correct handoff"
* "does the Core result panel show missing fields honestly?"
* "check the prompt export and mobile UI before committing"

### Should not trigger

* "run prompt validation tests" — use the repo's checks
* "publish Atlas One" — separate release workflow
* "verify a Core retry" — use the Core verifier

## Match the page to the diff

Atlas One has distinct root, docs and web UIs. Do not assume index.html,
docs/index.html and web/index.html are identical. Inspect the changed page and
its script references. Serve this checkout on an unused localhost port:

```bash
python3 -m http.server 18796 --bind 127.0.0.1 --directory "$PWD"
```

Use / for the root UI, /docs/ for the Pages variant, /web/ for the Java frontend.
A static server is deliberately backend-offline; web/app.js falls back from
/api/prompts to web/prompts.json. A fallback is not proof of a healthy Java or
MQ backend. Stop only the server process started by this verification.

## Drive the real controls

Use a fresh browser profile/context and temporary downloads. Capture console
errors and network failures, distinguishing the expected offline /api/prompts
response from unexpected missing assets.

* Enter a harmless marker such as "verify fixture: compare two cache designs".
* Select the mode involved in the diff and press the page's actual Generate
  control (root: generatePromptBtn; web: generateBtn).
* Read the visible route, editor and ChatGPT handoff. The marker must survive
  and the selected mode/pipeline must agree with the intended change.
* Trigger JSON export, intercept the download into a temporary directory and
  parse its contents. Compare the user input and generated fields, not just
  file existence. Never send the handoff to ChatGPT as part of this probe.
* If local save/load changed, use fresh localStorage, save then reload, and
  compare actual values. Probe empty input, an empty library search, or an
  unusual literal value such as <verify> without HTML execution.
* Check desktop (~1280px) and mobile (~390px), keyboard focus and the changed
  control's loading/empty/error states. A screenshot alone proves no action.

Do not call internal generate functions instead of clicking/typing. Capture
brief before/after evidence for the changed behavior and at least one adjacent
failure or empty state. A prompt preview is text generation, not task execution.

## Backend changes need separate evidence

src/AtlasServer.java binds a fixed 127.0.0.1:8766. Do not stop or reuse a service
already occupying it. For a required Java-backend probe, inspect the current
server source first and only start it when that port is free. Compile into a
temporary classes directory instead of invoking packaging/build launchers that
write out/ or dist/. Run java with -Djava.awt.headless=true to avoid opening the
operator's browser, and ATLAS_ONE_RUNS_DIR set to a temporary directory.

GET /api/health is a server liveness probe, not proof of execution or Core
availability. Do not POST to /api/execute, /api/decide or /api/core/runs, cancel
someone else's run, save to the brain or open/send to an external chat without
separate task authorization. Core-panel rendering can use an explicitly labelled
mock endpoint; fake documents never prove live Core/MQ/model integration.

If a backend claim cannot be reached without those permissions or dependencies,
report it BLOCKED or unverified while reporting the UI evidence separately.

## Shared verification rules

Read the current repo instructions. Inspect Git status, origin/main..HEAD and
the diff against origin/main, including untracked files. State the runnable
claim; for docs-only work without one, report SKIP. For an already merged fix,
name its commit or comparison. Run this checkout's command or screen, not an
installed copy and not an imported internal function. A successful test suite
is not this skill's runtime evidence.

Use temporary artifacts and fresh browser profiles. Capture stdout, stderr,
exit codes or screen excerpts, including at least one nearby failure/edge case.
For before/after, extract the selected base commit into another temporary
checkout and use identical inputs with separate output/state directories.

Report only; fix faults only when the task includes fixing. Do not publish,
push, promote memory, call paid models or change services without separate task
authorization. Stop only processes started by this run. Compare source-repo Git
status before and after probes; never reset or clean the user's work. Keep raw
captures outside the repo and redact private paths, hosts and secrets.

## Report

Lead with PASS, FAIL, BLOCKED or SKIP, then the claim. Give each command or UI
action, exit code and short evidence excerpt. Label fixture/mock data and name
untested paths. Separate offline behavior, rendering, actual source reads and
live model/MQ integration. Missing evidence is unknown, not healthy.
