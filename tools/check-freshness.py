#!/usr/bin/env python3
"""How old is every third-party component SailMaps pins?

    python3 -I tools/check-freshness.py [--months 6]

SailMaps' rule (docs/08-freshness.md): nothing it ships or builds with may be
more than six months old where upstream has a newer release. This lists, for
each pin, the date of the pinned commit and the newest release upstream, and
exits non-zero if a pin is older than the window while a newer release
exists. A pin older than the window whose newest release is that old too is
listed as "newest release" (nothing newer to move to).

Reads:
  tools/voices/components.txt        the voices build (sherpa-onnx and co)
  tools/comaps/COMAPS_COMMIT         CoMaps
  tools/comaps/3party-pins.txt       libraries compiled into the CoMaps core
  tools/comaps/BOOST_VERSION         Boost headers
  .github/workflows/*.yml            GitHub Actions pinned by commit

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


def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def commit_date(repo, url, ref):
    try:
        git("fetch", "-q", "--depth", "1", "--filter=blob:none", url, ref, cwd=repo)
        return datetime.date.fromisoformat(git("log", "-1", "--format=%cs", "FETCH_HEAD", cwd=repo).strip())
    except subprocess.CalledProcessError:
        return None


def version_key(tag):
    return [int(n) for n in re.findall(r"\d+", tag)]


def newest_tag(url, like):
    """The highest version tag of the same shape as the pinned one."""
    try:
        out = git("ls-remote", "--tags", "--refs", url)
    except subprocess.CalledProcessError:
        return None
    tags = [line.split("refs/tags/", 1)[1] for line in out.splitlines()]
    prefix = re.match(r"^\D*", like).group(0) if like else ""
    tags = [t for t in tags if VERSION_TAG.match(t) and t.startswith(prefix)]
    return max(tags, key=version_key) if tags else None


def pins():
    """(group, name, git url, ref) for every pin."""
    table = os.path.join(ROOT, "tools/voices/components.txt")
    for line in open(table, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            f = [x.strip() for x in line.split("|")]
            yield "voices", f[0], f[2], f[3]
    commit = open(os.path.join(ROOT, "tools/comaps/COMAPS_COMMIT")).read().strip()
    yield "comaps", "comaps", "https://github.com/comaps/comaps", commit
    for line in open(os.path.join(ROOT, "tools/comaps/3party-pins.txt"), encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#"):
            path, url, tag = [x.strip() for x in line.split("|")]
            yield "comaps", os.path.basename(path), url, "refs/tags/" + tag
    boost = open(os.path.join(ROOT, "tools/comaps/BOOST_VERSION")).read().split()[1]
    yield "comaps", "boost", "https://github.com/boostorg/boost", f"refs/tags/boost-{boost}"
    seen = set()
    for wf in glob.glob(os.path.join(ROOT, ".github/workflows/*.yml")):
        for m in re.finditer(r"uses:\s*([\w.-]+/[\w.-]+)@([0-9a-f]{40})", open(wf).read()):
            if m.group(0) not in seen:
                seen.add(m.group(0))
                yield "ci", m.group(1), "https://github.com/" + m.group(1), m.group(2)


def main():
    months = 6
    if len(sys.argv) == 3 and sys.argv[1] == "--months":
        months = int(sys.argv[2])
    cutoff = datetime.date.today() - datetime.timedelta(days=round(months * 30.44))
    stale = 0
    print(f"Pins older than {cutoff} ({months} months) fail where a newer release exists.\n")
    print(f"{'':8}{'component':36}{'pinned':20}{'date':12}newest release")
    with tempfile.TemporaryDirectory() as tmp:
        for group, name, url, ref in pins():
            repo = os.path.join(tmp, re.sub(r"\W", "_", url))
            if not os.path.isdir(repo):
                git("init", "-q", "--bare", repo)
            date = commit_date(repo, url, ref)
            short = ref.removeprefix("refs/tags/")
            like = short if VERSION_TAG.match(short) else None
            tag = newest_tag(url, like)
            tag_date = commit_date(repo, url, "refs/tags/" + tag) if tag else None
            if date is None:
                verdict = "UNKNOWN"
            elif date >= cutoff:
                verdict = "ok"
            elif tag_date and tag_date > date:
                verdict = "STALE"
                stale += 1
            else:
                verdict = "newest"   # nothing newer has been released
            newest = f"{tag} {tag_date}" if tag else "-"
            shown = short if len(short) <= 19 else short[:12]
            print(f"{verdict:8}{group + '/' + name:36}{shown:20}{str(date or '?'):12}{newest}")
    print(f"\n{stale} stale pin(s)." if stale else "\nNo stale pins.")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
