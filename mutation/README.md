# Mutation testing for Macro Core

This folder holds a small, reviewed mutation harness for `@sasjs/core` tests. It exists to answer one question per test suite: would the suite notice if the macro's behaviour changed? A test that runs and passes proves less than it appears to, so we deliberately break a macro in one reviewed place and see whether the test goes red.

It is not a general-purpose mutation engine and it is not a gate. The mutations themselves never run in CI (CI has no SAS server), so this is a manual tool for finding missing assertions; what CI does run is the unit tests for the harness logic and the check that every definition still matches its macro, neither of which needs a server.

## What a mutation is

A mutation is one exact find-and-replace on one macro, together with the test that should notice it. The definitions live in `mutations.json` and each entry names:

| Field | Meaning |
|---|---|
| `id` | Stable name for the mutation, used in the report and by `--only` |
| `macro` | Macro name, matching the file `<macro>.sas` in `base/` |
| `macroPath` | Optional path when the macro does not live in `base/` |
| `test` | Test name passed to `sasjs test`, without the `.test` suffix |
| `find` / `replace` | The exact change. `find` must match the macro source exactly once |
| `expected` | `killed` when the suite should catch it, `survived` only for a documented equivalent mutant |
| `description` | What behaviour the change breaks, in one sentence |
| `note` | Optional: why a survivor is acceptable |

Adding a mutation is a code review, not a build step: the change must be plausible, it must stay inside the macro's documented contract, and the reviewer must say which assertion should catch it.

## What the runner does

For every definition, against a real SAS environment:

1. Copies the repo's macro folders into a temporary project, so the working tree is never modified. The unmutated source is read from this repository at the start of each definition, which means one mutation can never leak into the next.
2. Applies the change and refuses to continue unless it matched exactly once.
3. Runs `sasjs cb` to compile and build the service pack.
4. Reads the compiled copy of the test program back (`sasjsbuild/tests/...`) and compares the counts with the unmutated build: exactly one occurrence of the original text must have become exactly one occurrence of the replacement. The compiled program is what the server runs. A plain substring search would prove nothing here, because replacement text such as `dlm=%str(,)` already appears in a macro's documentation examples, and the whole library pack cannot be used for the same reason.
5. Deploys to an isolated app location and runs the test the definition names, or every covering test with `--all-covering`.
6. Restores the file and moves on.

An unmutated baseline runs first and must pass, otherwise the run stops: a suite that is already red cannot demonstrate anything.

## Which tests run

A definition names one test, but the macro is usually exercised by more than that test. The runner reads the compiled test programs under `sasjsbuild/tests/` and finds the ones that contain the macro's own definition (`%macro <name>(`), which is the list of tests that actually execute that macro, directly or through any number of intermediate macros. The anchor is the definition, not the text a mutation changes: a line such as `dlm=%str( )` appears in dozens of unrelated macros, so matching on it would claim coverage that does not exist.

The definition's named test must be in that list, otherwise the run stops: a definition pointing at a test that does not run the macro would read as a clean survivor without measuring anything.

By default the runner executes only the named test, which keeps a run short, and prints how many tests cover the macro. `--all-covering` executes every covering test and treats the mutation as killed if any of them fails, which is what an audit pass should use.

## Outcomes

| Outcome | Meaning |
|---|---|
| `killed` | The test failed, so the suite noticed the change |
| `survived` | The test passed, so the suite did not notice the change |
| `invalid` | The mutation did not compile, or did not reach the compiled output. Not evidence either way |
| `error` | The run could not obtain a result (deploy failure, service not there, timeout). Not evidence either way |

Survival is not automatically a defect. A change may be equivalent for every input the macro accepts, or it may touch behaviour outside the documented contract. Both cases are recorded as `expected: survived` with a note, so the report shows a genuine gap as a mismatch rather than hiding it.

The exit code is `1` when any outcome differs from the reviewed expectation, or when anything is invalid or errored, so the tool can drive a local fix loop.

## Running it

The target must already be authenticated. From the repository root:

```bash
sasjs auth login -t server
node mutation/run.mjs --target server
```

The runner deploys to `<target appLoc>-mutation` by default and refuses to run if that resolves to the target's own app location. Override it with `--app-loc` when a different throwaway location is more convenient.

Useful options:

```bash
node mutation/run.mjs --only getvarlist-quote-single   # one definition
node mutation/run.mjs --keep                           # leave the temp project behind
node mutation/run.mjs --report /tmp/mutation.json      # machine readable copy
node mutation/run.mjs --all-covering --only <id>       # every test that runs the macro
```

`--cli <path>/build/index.js` points the runner at a specific CLI build; without it the runner uses an installed `node_modules/@sasjs/cli`, and otherwise `npx @sasjs/cli@latest`.

## Safety

- Never deploy to the app location your application actually uses. The default suffix exists to keep mutated code away from it, and the runner refuses an exact match.
- The temporary project is deleted at the end of the run unless `--keep` is given. Nothing is written to this repository apart from an optional `--report` file.
- The isolated app location is left deployed. It contains mutated code, so treat it as scratch: point `--app-loc` at a location you are willing to overwrite.
- A CLI timeout does not prove the remote SAS work has stopped. Investigate an uncertain run before drawing conclusions from it.
- Keep credentials in `.env.<target>` (git ignored) or in environment variables. Never put them in a definition or a report.
- `--keep` retains the temporary project, which is a copy of the working tree and therefore includes `.env.<target>` and the token it holds. Delete the kept directory as soon as you are done inspecting it.

## Measurements

From a run of the eight `mf_getvarlist` definitions against `sas.4gl.io`:

| Figure | Value |
|---|---|
| Wall time per definition | 27-33 seconds, including compile, build, deploy and the test |
| Whole default run | about four and a half minutes for eight definitions plus the baseline |
| Audit run with `--all-covering` | 117 seconds for one equivalent survivor across its 28 covering tests |
| Tests that execute `mf_getvarlist` | 28 distinct tests behind 35 compiled programs; 12 macros depend on it directly |
| Equivalent mutants | one of the eight, recorded as an expected survivor with a note |
| Review effort | five review rounds, eight findings, all of them in the runner rather than in the macros |

The first two figures are per definition and scale with the number of macros in the target, since the compile builds the whole library each time. The `--all-covering` figure is per covering test, so it grows with how widely the macro is used: `mf_getvarlist` is deliberately one of the more widely used base macros.

## What the tests here cover

`mutation/lib.mjs` holds the logic that decides whether a change was applied and what an outcome means; `mutation/lib.test.mjs` tests it with `node --test mutation/lib.test.mjs`, and needs no SAS server:

```bash
node --test mutation/lib.test.mjs
```
