# Voice prompts with Piper voices, in the Harbour build too

Sailfish OS gives store apps no speech engine (`01-research-comaps.md` §8).
Until now the Harbour build only showed prompts on screen, and the Chum build
spoke through a separately installed `piper` or espeak-ng.

Now the app can carry its own engine. The voices build (`CONFIG+=voices`)
runs Piper voices inside the app, through the C API of
[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx). The user downloads a
voice in the app, and prompts are spoken offline. That is allowed in both
the Harbour and Chum builds.

## What the user sees

- **Settings → Voices** (only in builds that can use Piper voices) opens the
  voices page.
- **The voices page** lists every Piper voice for the UI language: the
  phone's region first, then by name, with medium quality before low and high.
  It shows each voice's country, quality and download size.
  - Tap a voice to download it; tap it again to cancel.
  - An installed voice has Delete in its context menu.
  - The voice that is speaking is marked "in use".
- **Voice prompts** in Settings stays off until a voice is installed. Until
  then it says "Download a voice to hear prompts".
- **About** credits sherpa-onnx, ONNX Runtime, espeak-ng and Piper. Its
  pull-down menu opens **Licences**, with every component and its licence
  text.
- Each voice's model card (its licence and credits) is downloaded with it
  and shown from the voice's context menu ("Licence and credits").

## How it fits together

```
src/speech.*                  engine choice; say()/stop(); plays the WAV (QSoundEffect)
src/voices/sherpatts.*        sherpa-onnx C API on a worker thread -> WAV   (CONFIG+=voices)
src/voices/pipervoice.*       makes a Piper voice readable by sherpa-onnx    (plain Qt)
src/voices/voicedownloader.*  Piper's catalogue + downloads                  (plain Qt)
/usr/share/harbour-sailmaps/lib/              libsherpa-onnx-c-api.so, libonnxruntime.so
/usr/share/harbour-sailmaps/espeak-ng-data/   phoneme data and dictionaries (19 MB)
~/.local/share/org.sailmaps/SailMaps/voices/  downloaded voices
```

### Engine order

Speech picks the first engine that works for the current language:

1. **Built in** (voices build): a Piper voice for the language is in the
   voices folder.
2. **`piper` executable** (Chum build): the same voice files.
3. **espeak-ng** (Chum build).

### Converting a voice for sherpa-onnx

A Piper voice is `<name>.onnx` plus `<name>.onnx.json`. sherpa-onnx needs two
things the JSON holds, in different places:

- metadata inside the ONNX file;
- a `tokens.txt`.

sherpa's own script (`scripts/piper/add_meta_data.py`) rewrites the model
with the `onnx` Python package. `PiperVoice::prepare` gets the same result
in plain Qt:

- **Tokens.** It writes `<name>.onnx.tokens.txt` from `phoneme_id_map`.
- **Metadata.** An ONNX file is one serialized protobuf `ModelProto`, and
  `metadata_props` is its repeated field 14. Fields appended to the end of a
  serialized message are merged when it is parsed. So `prepare` appends
  entries to the 60 MB file without rewriting it.
- **The values** are the ones sherpa's script sets:
  - `comment=piper`, `model_type=vits`, `version=1`, `has_espeak=1`;
  - `language`, the English name, which sherpa compares against "English";
  - `voice`, the espeak voice;
  - `n_speakers`;
  - `sample_rate` (22500 is corrected to 22050).
- **It reads the model first.** It walks the top-level fields, skipping the
  graph, so it can refuse:
  - a file that is not an ONNX model;
  - a truncated file;
  - a model that already has metadata, such as one sherpa converted. That
    one is left alone.
- **Who runs it.** The downloader runs it after a download, and Speech runs
  it when it picks a voice. So voices copied in by hand work as well.
- **Piper is unaffected.** Piper itself still runs the converted file.

Chinese voices that need a pinyin phonemiser are refused; sherpa's
equivalent needs extra files.

### Synthesis

- **Threading.** `SherpaTts` loads the voice once and keeps it until the
  language changes. Synthesis runs on one worker thread.
- **Threads per prompt.** Each prompt uses up to 4 threads and writes a WAV
  file. Speech plays it with QSoundEffect, as the Chum build plays Piper's
  output.
- **A newer prompt wins.** One still queued is dropped. One being
  synthesised stops at its next sentence: the progress callback returns 0.
  So a stale "in 300 m" is never spoken after a newer prompt.

### Downloads

- **Catalogue.** Piper's own `voices.json`, from
  `https://huggingface.co/rhasspy/piper-voices/resolve/main`. It is cached
  for the next start.
- **Checks.** Each file is written as `.download`, checked against the
  catalogue's size and MD5, and only then renamed.
- **Order.** The model is renamed before its config, and Speech ignores a
  model without a config. So a voice never appears half-installed.

## Building

```
tools/voices/fetch-sherpa.sh aarch64 harbour-sailmaps/sherpa-prebuilt
cd harbour-sailmaps && mb2 -t SailfishOS-5.2.0.15-aarch64 build
```

- **The spec** adds `CONFIG+=voices` when `sherpa-prebuilt/` exists, as it
  does for the CoMaps core.
- **`fetch-sherpa.sh`** builds sherpa-onnx (`tools/voices/SHERPA_VERSION`)
  from source:
  - with the component versions in `tools/voices/components.txt`, which
    are newer than the ones sherpa-onnx pins (see
    [08-freshness.md](08-freshness.md)). `sherpa-deps.py` points
    sherpa-onnx's CMake downloads at them, so the build needs no network
    once they are fetched.
  - aarch64 in the Sailfish platform SDK (as the CoMaps core is), x86_64
    on the host for the tests.
  - `libonnxruntime.so` is ONNX Runtime as prebuilt for sherpa-onnx
    (glibc 2.17).
  - `espeak-ng-data` is compiled from the same espeak-ng source, so data
    and code match.
- **Why 1.13.x.** sherpa-onnx 2.0 removed the built-in espeak-ng and expects
  text that is already phonemised, so the version stays on 1.13.x.
- **Harbour:**
  - The two libraries are installed in `/usr/share/harbour-sailmaps/lib`,
    the one place Harbour lets an app keep private libraries. The binary
    finds them through its RPATH.
  - The spec keeps them out of the package's Provides and Requires.
  - The libraries need only libc, libm, libstdc++ and libgcc_s (ONNX
    Runtime also libdl, librt, libpthread), all on Harbour's list.
  - Playback uses libQt5Multimedia, which is also allowed.
- **Size.** About 57 MB unpacked: ONNX Runtime is 35 MB.
- **Targets.** aarch64 only. There is no armv7hl or i486 ONNX Runtime
  build for sherpa-onnx, so those RPMs are made without voices.
- **CI:**
  - The `voices-core` job builds sherpa-onnx for aarch64 (cached until
    `tools/voices/` changes). The aarch64 RPM is built with it, and Jolla's
    validator checks it.
  - The test job builds it for x86_64 (also cached), so the suite runs the
    built-in engine.
  - The test job also speaks with a real Piper voice (`fi_FI-harri-low`)
    after the app's own conversion.

## Licences

sherpa-onnx is Apache-2.0 and ONNX Runtime is MIT, but sherpa-onnx 1.13
links **espeak-ng (GPL-3.0-or-later)** and Eigen (MPL-2.0) into
`libsherpa-onnx-c-api.so`. An RPM built with `CONFIG+=voices` therefore
contains GPL-3.0 code. SailMaps' own code stays MIT, which is compatible.
The project meets the GPL's terms as follows; [07-licences.md](07-licences.md)
has the details.

- Every component's licence files are installed with the app and shown on
  the Licences page.
- `tools/voices/components.txt` pins every component's source.
  `tools/voices/source-bundle.sh` archives that source, and each release
  publishes the archive next to the RPMs.
- Builds without voices contain no GPL code.
- If any component's source cannot be fetched at its pin
  (`tools/voices/check-sources.sh`), CI builds and releases without the
  voices until it can. This happened in December 2026: microsoft/onnxruntime
  could not be fetched publicly, so releases went out without voices
  ([09-ci-and-release.md](09-ci-and-release.md)).

Piper voices carry their own licences (most are CC-BY or public domain; some
are non-commercial). The app downloads them on the user's request, with
their model cards, and ships none.

## Tests

| Test | Proves |
|---|---|
| `test/voices/` `prepare` | tokens and metadata as sherpa's script makes them; idempotent; values from the JSON |
| `notAModel` | a non-ONNX or truncated file is refused and left alone |
| `catalogue`, `downloadAndRemove`, `damagedAndMissing`, `cancel` | Piper's catalogue layout from a local HTTP server: filtering and order, MD5 and size checks, 404, cancel, delete, cached catalogue; a downloaded voice is prepared |
| `builtInEngine` (with `SHERPA_DIR`) | the real sherpa-onnx and espeak-ng speak through `Speech` with a tiny model that has Piper's signature (`fixtures/`, `make-fake-piper.py`): the appended metadata is accepted, a newer prompt supersedes an older one |
| `builtInRealVoice` (CI) | a real Piper voice, converted by the app, speaks 1–10 s for a Finnish prompt |
| `test/cpp` | the app compiles and links with `CONFIG+=voices` |
| `test/pageload` | the voices page with a catalogue; Settings in the voices build |

Not verified: on a phone, how fast and how good synthesis is on its CPU,
and how playback sounds through Sailfish's audio stack.
