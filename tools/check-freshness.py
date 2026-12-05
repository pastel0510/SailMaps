#!/usr/bin/env python3
"""How old is every third-party component SailMaps pins? Optionally move the
pins to upstream's newest releases.

    python3 -I tools/check-freshness.py [--months 6] [--update] [--report FILE]

SailMaps' rule (docs/08-freshness.md): nothing it ships or builds with may be
more than six months old where upstream has a newer release. This lists, for
each pin, the date of the pinned commit and the newest release upstream, and
exits non-zero if a pin is older than the window while a newer release
exists. A pin older than the window whose newest release is that old too is
listed as "newest" (nothing newer to move to).

--update first moves each pin as tools/update-rules.txt says (by default to
the newest release) and rewrites the files below; the weekly workflow
(.github/workflows/update.yml) then builds and tests the result before it
lands on main. GitHub Actions are left to Dependabot.

--report FILE writes the table and the changes as Markdown, for the
workflow's commit message and issue.

Reads (and with --update writes):
  tools/voices/components.txt        the voices build (sherpa-onnx and co)
  tools/voices/SHERPA_VERSION        sherpa-onnx's version, kept in step
  tools/comaps/COMAPS_COMMIT         CoMaps
  tools/comaps/3party-pins.txt       libraries compiled into the CoMaps core
  tools/comaps/BOOST_VERSION         Boost headers
  .github/workflows/*.yml            GitHub Actions pinned by commit (read only)

Uses git only (no API tokens): each pinned commit and the newest tag are
fetched shallowly into a temporary directory.
"""
import datetime
import glob
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERSION_TAG = re.compile(r"^(?:v|R_|VER-|release-|boost-)?\d+(?:[._-]\d+)+$")
SHA = re.compile(r"^[0-9a-f]{40}$")


def path(rel):
    return os.path.join(ROOT, rel)


def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


class Repos:
    """Shallow, blob-less fetches into one bare repository per URL."""

    def __init__(self, tmp):
        self.tmp = tmp
        self.tags = {}

    def repo(self, url):
        r = os.path.join(self.tmp, re.sub(r"\W", "_", url))
        if not os.path.isdir(r):
            git("init", "-q", "--bare", r)
        return r

    def fetch(self, url, ref):
        """The commit REF names, or None."""
        try:
            git("fetch", "-q", "--depth", "1", "--filter=blob:none", url, ref, cwd=self.repo(url))
            return git("rev-parse", "FETCH_HEAD^{commit}", cwd=self.repo(url)).strip()
        except subprocess.CalledProcessError:
            return None

    def date(self, url, ref):
        commit = self.fetch(url, ref)
        if commit is None:
            return None
        return datetime.date.fromisoformat(git("log", "-1", "--format=%cs", commit, cwd=self.repo(url)).strip())

    def file(self, url, ref, name):
        """A file of the tree at REF (blobs are fetched on demand)."""
        try:
            git("fetch", "-q", "--depth", "1", url, ref, cwd=self.repo(url))
            return git("show", f"FETCH_HEAD:{name}", cwd=self.repo(url))
        except subprocess.CalledProcessError:
            return None

    def newest_tag(self, url, like=None, prefix=None, only=None):
        """The highest version tag of the same shape as LIKE, or starting with
        PREFIX (and in ONLY, if given)."""
        if url not in self.tags:
            try:
                out = git("ls-remote", "--tags", "--refs", url)
                self.tags[url] = [line.split("refs/tags/", 1)[1] for line in out.splitlines()]
            except subprocess.CalledProcessError:
                self.tags[url] = []
        if prefix is None:
            prefix = re.match(r"^\D*", like).group(0) if like else ""
        tags = [t for t in self.tags[url] if VERSION_TAG.match(t) and t.startswith(prefix)
                and (only is None or t in only)]
        return max(tags, key=version_key) if tags else None


def version_key(tag):
    return [int(n) for n in re.findall(r"\d+", tag)]


class Pin:
    """One pinned component: where it is written, how it is named there."""

    def __init__(self, group, name, url, ref, kind):
        self.group, self.name, self.url, self.ref, self.kind = group, name, url, ref, kind

    @property
    def key(self):
        return f"{self.group}/{self.name}"

    @property
    def short(self):
        return self.ref.removeprefix("refs/tags/")


def pins():
    for line in open(path("tools/voices/components.txt"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            f = [x.strip() for x in line.split("|")]
            yield Pin("voices", f[0], f[2], f[3], "components")
    commit = open(path("tools/comaps/COMAPS_COMMIT")).read().strip()
    yield Pin("comaps", "comaps", "https://github.com/comaps/comaps", commit, "comaps")
    for line in open(path("tools/comaps/3party-pins.txt"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            p, url, tag = [x.strip() for x in line.split("|")]
            yield Pin("comaps", os.path.basename(p), url, "refs/tags/" + tag, "3party")
    boost = open(path("tools/comaps/BOOST_VERSION")).read().split()[1]
    yield Pin("comaps", "boost", "https://github.com/boostorg/boost", f"refs/tags/boost-{boost}", "boost")
    seen = set()
    for wf in sorted(glob.glob(path(".github/workflows/*.yml"))):
        for m in re.finditer(r"uses:\s*([\w.-]+/[\w.-]+)@([0-9a-f]{40})", open(wf).read()):
            if m.group(0) not in seen:
                seen.add(m.group(0))
                yield Pin("ci", m.group(1), "https://github.com/" + m.group(1), m.group(2), "action")


def rules():
    out = {}
    for line in open(path("tools/update-rules.txt"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            key, rule, _why = [x.strip() for x in line.split("|", 2)]
            out[key] = rule.split()
    return out


def replace_in(rel, old, new, count=1):
    p = path(rel)
    text = open(p, encoding="utf-8").read()
    if text.count(old) != count:
        sys.exit(f"check-freshness: {rel}: expected {count} of {old!r}")
    open(p, "w", encoding="utf-8").write(text.replace(old, new))


def write(pin, new):
    """Record NEW (a ref as in components.txt) for PIN in its file."""
    short = new.removeprefix("refs/tags/")
    if pin.kind == "components":
        p = path("tools/voices/components.txt")
        lines = open(p, encoding="utf-8").read().split("\n")
        for i, line in enumerate(lines):
            f = line.split("|")
            if len(f) > 3 and f[0].strip() == pin.name and not line.lstrip().startswith("#"):
                f[3] = f[3].replace(pin.ref, new)
                lines[i] = "|".join(f)
        open(p, "w", encoding="utf-8").write("\n".join(lines))
        if pin.name == "sherpa-onnx":
            open(path("tools/voices/SHERPA_VERSION"), "w").write(short.removeprefix("v") + "\n")
    elif pin.kind == "comaps":
        open(path("tools/comaps/COMAPS_COMMIT"), "w").write(new + "\n")
    elif pin.kind == "3party":
        p = path("tools/comaps/3party-pins.txt")
        text = open(p, encoding="utf-8").read()
        text = re.sub(rf"(\| *){re.escape(pin.short)}( *)$",
                      lambda m: m.group(1) + short + m.group(2), text, count=1, flags=re.M)
        open(p, "w", encoding="utf-8").write(text)
    elif pin.kind == "boost":
        open(path("tools/comaps/BOOST_VERSION"), "w").write(f"boost {short.removeprefix('boost-')}\n")


def target(pin, rule, repos, current):
    """The ref PIN should move to under RULE, or None to stay."""
    if pin.kind == "action":
        return None   # Dependabot
    kind = rule[0] if rule else "latest"
    if kind == "hold":
        return None
    if kind == "sherpa":
        sherpa = current["voices/sherpa-onnx"]
        text = repos.file(sherpa.url, sherpa.ref, "cmake/" + rule[1])
        m = re.search(r"[0-9a-f]{40}", text or "")
        return m.group(0) if m else None
    if kind == "prebuilt":
        # The newest version published both as a prebuilt and upstream (whose
        # source the release must offer): the prebuilt repository also has
        # patch releases of its own that upstream never made.
        repos.newest_tag(pin.url, like=pin.short)   # fills repos.tags
        upstream = set(repos.tags.get(pin.url, []))
        tag = repos.newest_tag(rule[1], prefix="v", only=upstream)
        return "refs/tags/" + tag if tag else None
    if kind == "series":
        tag = repos.newest_tag(pin.url, prefix=rule[1])
    elif pin.kind == "comaps":
        tag = repos.newest_tag(pin.url, prefix="v")
        return repos.fetch(pin.url, "refs/tags/" + tag) if tag else None
    elif VERSION_TAG.match(pin.short):
        tag = repos.newest_tag(pin.url, like=pin.short)
    else:
        return None   # a commit with no rule: nothing to compare it with
    return "refs/tags/" + tag if tag else None


def main():
    args = sys.argv[1:]
    months, update, report = 6, False, None
    while args:
        a = args.pop(0)
        if a == "--months":
            months = int(args.pop(0))
        elif a == "--update":
            update = True
        elif a == "--report":
            report = args.pop(0)
        else:
            sys.exit(__doc__)
    cutoff = datetime.date.today() - datetime.timedelta(days=round(months * 30.44))
    rule_of = rules()
    stale, rows, changes = [], [], []
    with tempfile.TemporaryDirectory() as tmp:
        repos = Repos(tmp)
        current = {}
        for pin in list(pins()):   # read every file before any is rewritten
            current[pin.key] = pin
            old = pin.ref
            if update:
                new = target(pin, rule_of.get(pin.key), repos, current)
                if new and new != pin.ref:
                    new_date, old_date = repos.date(pin.url, new), repos.date(pin.url, pin.ref)
                    # Never move backwards (a rule's newest can be older than a hand-picked pin).
                    if new_date and (old_date is None or new_date >= old_date):
                        write(pin, new)
                        pin.ref = new
                        changes.append((pin.key, old.removeprefix("refs/tags/"), pin.short))
            date = repos.date(pin.url, pin.ref)
            like = pin.short if VERSION_TAG.match(pin.short) else None
            tag = repos.newest_tag(pin.url, like=like)
            tag_date = repos.date(pin.url, "refs/tags/" + tag) if tag else None
            if date is None:
                verdict = "UNKNOWN"
            elif date >= cutoff:
                verdict = "ok"
            elif tag_date and tag_date > date:
                verdict = "STALE"
                rule = rule_of.get(pin.key)
                stale.append((pin.key, " ".join(rule) if rule else "latest"))
            else:
                verdict = "newest"   # nothing newer has been released
            newest = f"{tag} {tag_date}" if tag else "-"
            shown = pin.short if len(pin.short) <= 19 else pin.short[:12]
            rows.append((verdict, pin.key, shown, str(date or "?"), newest))

    print(f"Pins older than {cutoff} ({months} months) fail where a newer release exists.\n")
    print(f"{'':8}{'component':36}{'pinned':20}{'date':12}newest release")
    for r in rows:
        print(f"{r[0]:8}{r[1]:36}{r[2]:20}{r[3]:12}{r[4]}")
    for key, old, new in changes:
        print(f"updated {key}: {old} -> {new}")
    print(f"\n{len(stale)} stale pin(s)." if stale else "\nNo stale pins.")
    if report:
        with open(report, "w", encoding="utf-8") as f:
            if changes:
                f.write("Updated:\n\n")
                f.writelines(f"- {k}: {o} → {n}\n" for k, o, n in changes)
                f.write("\n")
            if stale:
                f.write("Older than the window while a newer release exists (held by tools/update-rules.txt"
                        " or the workflows; needs a person):\n\n")
                f.writelines(f"- {k} (rule: {r})\n" for k, r in stale)
                f.write("\n")
            f.write(f"<details><summary>All pins (window: since {cutoff})</summary>\n\n"
                    "| | component | pinned | date | newest release |\n|---|---|---|---|---|\n")
            f.writelines(f"| {' | '.join(r)} |\n" for r in rows)
            f.write("\n</details>\n")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
