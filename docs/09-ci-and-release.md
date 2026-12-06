# CI, versions and releases

Three workflows in `.github/workflows`:

- **`build.yml`** runs on every push, pull request and `v*` tag (other tags, such as the render test's pre-release, build nothing). It:
  - runs the lint gate (`lint.yml`, below);
  - runs the off-device suite;
  - runs the app with the real Silica in the SDK and screenshots it;
  - builds the CoMaps core and sherpa-onnx (cached);
  - builds the aarch64, armv7hl and i486 RPMs in the Sailfish SDK;
  - runs Jolla's Harbour validator on them;
  - publishes a release (below).
- **`update.yml`** runs every Monday. It moves the third-party components to
  their newest releases, tests the result with `build.yml`, and lands it on
  `main` (docs/08-freshness.md). It also moves the lint hooks to their
  newest releases (`pre-commit autoupdate`).
- **`lint.yml`** is called by `build.yml`. A release is published only when
  it passes, and the weekly update lands on `main` only when it passes.

## Lint

The hooks are in `.pre-commit-config.yaml`. CI runs exactly what a developer
runs:

```
pip install -r tools/lint/requirements.txt
pre-commit install            # check every commit
pre-commit run --all-files    # everything, as CI does
```

| Hook | Checks |
|---|---|
| shellcheck | the shell scripts, warnings and errors |
| ruff | Python: syntax, undefined names, likely bugs (bugbear), shebangs (`ruff.toml`) |
| clang-format | the app's C++ in `harbour-sailmaps/src`, in the style of `.clang-format` (Qt Creator's) |
| actionlint | the workflows, including shellcheck on their `run:` scripts |
| pre-commit-hooks | trailing whitespace, final newline, YAML and JSON syntax, merge markers, shebangs on executables, large files |

QML and JavaScript are checked by `qmllint` in the off-device suite
(`test/run-tests.sh`), which needs Qt 5's qmllint. Patches, test fixtures and
the `.ts` translation files are left alone: their whitespace is content.

Dependabot moves `pre-commit` itself (`tools/lint/requirements.txt`).

## Versions

Every commit on `main` gets a version of its own, one higher than the last:

    X.Y.N   X.Y from the spec's Version (harbour-sailmaps/rpm/harbour-sailmaps.spec)
            N = the spec's patch number + the commits on main since that line changed

`tools/version.sh` works it out. CI writes it into the spec before building,
and the spec passes it to the app, which shows it under About. With
`Version: 0.1.0` in the spec, the 29th commit on main after it is 0.1.29.

- **A bigger step.** To start 0.2, set `Version: 0.2.0` in the spec. The next
  commits are then 0.2.0, 0.2.1, … (the patch count starts again at the
  commit that changed the line).
- **Branches and pull requests.** These build as the same X.Y.N, with
  Release `0.<commit count>` instead of `1` (Harbour allows only digits,
  periods and underscores there). RPM then sorts them below main's
  build of that version, so main's next release replaces such a test build
  on a phone.
- **A build on your own machine.** It uses the spec as written (0.1.0-1).

## Releases

- **Every commit to `main`.** A push or a merged pull request is published
  as GitHub release `vX.Y.N` once its tests and builds pass. The release has
  the RPMs for every architecture, the source of the bundled voice components
  (docs/07-licences.md), checksums and a signed build attestation. Its notes
  start with the AI usage notice from the top of README.md (the build fails
  without it), then list the commits since the previous release.
  If main has moved on by the time a build would publish, that build skips
  its release and the newer commit's build publishes everything: GitHub
  refuses the workflow a tag on a commit whose workflow files differ from
  main's (this is what stopped v0.1.39). To install on a phone,
  download the aarch64 RPM from the newest release
  (<https://github.com/pastel0510/SailMaps/releases/latest>) and open it on
  the phone, or run `pkcon install-local` on it.
- **A tag.** A tag such as `v0.1.0-preview.1` is still published under its own
  name, as the spec's Version, with the notes of the newest `.changes`
  entry. A tag with a `-` is marked as a pre-release.
- **Without publishing.** A manual run of `build.yml` (Actions → SailfishOS
  build → Run workflow) on `main` publishes only if "Publish a release" is
  ticked.

**Releases without the built-in voices.** A release that contains the voices
must also carry their complete source (docs/07-licences.md). At the start of
each build, `tools/voices/check-sources.sh` checks that every voice
component's source can be fetched. If one cannot, the whole run builds,
tests and releases without the voices: navigation prompts are shown but not
spoken, and the release notes say so. The weekly update keeps an issue open
about it. The voices come back by themselves in the first build after the
source can be fetched again.

The Harbour validator does not hold back a release: a rule that only the
Harbour store applies should not stop a build for Chum or sideloading. Its
result is in the run's summary.

## The Sailfish SDK

`build.yml` pins the SDK image by digest (`RELEASE` and `SDK_DIGEST`). Neither
Dependabot nor the weekly update moves it. When Jolla releases a new SDK,
bump both together, and check that the Harbour validator still passes.
