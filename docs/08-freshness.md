# Freshness: no component older than six months

SailMaps ships third-party code in two builds: the CoMaps core
(`CONFIG+=comaps`) and the built-in voices (`CONFIG+=voices`). Its rule:
**nothing it ships or builds with is more than six months old where upstream
has a newer release.** Where the newest release is itself older, that
release is used. An unreleased development snapshot is not a better choice
than a release.

`tools/check-freshness.py` checks every pin against upstream with git and
fails if one breaks the rule:

```
python3 -I tools/check-freshness.py            # --months N for another window
```

It reads the files below. With `--update` it first moves them to upstream's
newest releases. A workflow does that every week, so that SailMaps keeps up
without anyone having to remember it (next section).

## Kept up to date every week

`.github/workflows/update.yml` runs on Mondays, and on demand from the
Actions tab:

1. `check-freshness.py --update` moves every pin to upstream's newest
   release, unless `tools/update-rules.txt` holds it to a series or ties it
   to sherpa-onnx's own pins. Each rule there says why.
2. The full build runs on the result: the off-device tests, the SDK builds
   and Jolla's Harbour validator. It runs even when nothing moved, so that a
   change in the SDK image, a runner or a download shows within a week.
3. If something moved and everything passed, the update goes on `main` as
   a commit of its own. That makes a new version, released like any other
   commit to main (docs/09-ci-and-release.md).
4. If something failed, or a held component fell out of the six-month
   window, the workflow opens an issue, "Weekly component update needs
   attention", with the report. It adds to that issue each week and closes
   it once a week passes cleanly. Nothing reaches `main` from a failed
   update.

GitHub Actions are updated by Dependabot (`.github/dependabot.yml`): a
workflow's token may not change workflow files. The Sailfish SDK image moves
by hand, when Jolla releases a new SDK.

To change how a component moves (for example, once sherpa-onnx 2.x can be
used), edit its line in `tools/update-rules.txt`.

## Where the pins are

| File | What it pins |
|---|---|
| `tools/comaps/COMAPS_COMMIT` | CoMaps itself |
| `tools/comaps/3party-pins.txt` | the libraries compiled into the CoMaps core: newer releases than CoMaps' own submodule commits, checked out by `fetch.sh` |
| `tools/comaps/BOOST_VERSION` | Boost headers, from Boost's release (not the build machine's) |
| `tools/voices/components.txt` | sherpa-onnx and every component compiled into the voices library; `fetch-sherpa.sh` builds sherpa-onnx from source with exactly these (`sherpa-deps.py`) |
| `.github/workflows/build.yml` | GitHub Actions by commit, and the Sailfish SDK image by digest |

## What the first update took

- **CoMaps' libraries.** CoMaps pins its submodules at commits up to two
  years old: ICU 75, HarfBuzz 9, expat 2.6. `3party-pins.txt` moves them to
  the newest releases (ICU 79, HarfBuzz 15, expat 2.11, …). ICU also needs
  its data file rebuilt to match. `fetch.sh` does that as CoMaps' own
  `3party/icu/README.md` describes, and adds the source files new ICU
  releases need (`icu-extra-sources.txt`).
- **Not bumped there:**
  - CoMaps' protobuf, its own fork, which its generated code depends on;
  - glaze, gflags, glfw, imgui, glm, just_gtfs and fast_obj, which are
    fetched for CMake but not compiled into the app.
- **sherpa-onnx.** Its prebuilt wheel was built with dependencies from
  2024–2025. The voices library is now built from sherpa-onnx's 1.13.8 tag
  with newer versions:
  - kaldi-native-fbank 1.23.3;
  - kaldi-decoder 0.3.2, with kaldifst 1.9.2 and openfst 2026-11-21;
  - simple-sentencepiece 0.12;
  - kissfft 131.2.0.

  aarch64 is built in the Sailfish platform SDK.
- **Kept where they are:**
  - sherpa-onnx stays on 1.13.x. 2.x needs a pronunciation dictionary
    instead of espeak-ng and cannot read arbitrary street names.
  - kaldi-decoder stays on the 0.3 line. 0.4 and later are for sherpa-onnx
    2.x.
  - piper-phonemize stays at sherpa-onnx's pin from 2026-06. Its 1.6
    release changed its build in ways 1.13.x cannot use.
- **CI.** `actions/cache` moved from v4 to v6. Everything else was
  current.

## Newest release, but older than six months

| Component | Newest release |
|---|---|
| kissfft | 131.2.0 (2025-09) |
| simple-sentencepiece | 0.12 (2026-04) |
| nlohmann-json | 3.12.0 (2025-04) |
| Eigen | 5.0.1 (2025-11) |
| fast_double_parser | 0.8.1 (2025-05) |

These projects are maintained but have not released since. The check
lists them as "newest".

## Outside the rule

The phone's own system libraries (Qt 5.6, glibc, libstdc++) come with
Sailfish OS, not with SailMaps.
