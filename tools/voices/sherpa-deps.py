#!/usr/bin/env python3
"""Point sherpa-onnx's CMake dependency downloads at the pinned sources.

    sherpa-deps.py SHERPA_SRC DEPS_DIR COMPONENTS_TXT
    sherpa-deps.py --file SHERPA_SRC CMAKE_FILE PREFIX LOCAL_FILE   (one rewrite)

Archives inside SHERPA_SRC are named ${CMAKE_SOURCE_DIR}/..., so the tree can
be built wherever it is mounted.

Reads components.txt. Each component whose last column names where sherpa-onnx's
build fetches it is fetched with git at its pinned ref and packed with
`git archive` into DEPS_DIR (once). Each place it is fetched from is then
rewritten so that PREFIX_URL is that local archive, PREFIX_URL2 is empty and
PREFIX_HASH is the archive's SHA-256:

    file.cmake:PREFIX           SHERPA_SRC/cmake/file.cmake
    @parent/path.cmake:PREFIX   path.cmake inside component `parent`'s source:
                                its archive is unpacked, rewritten and packed
                                again (nesting can go deeper)

The build then uses exactly the versions in components.txt, newer than the
ones sherpa-onnx pins, and needs no network (the Sailfish SDK container has
none).

Run with python3 -I: it reads only its arguments.
"""
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tarfile


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def git_archive(name, url, ref, deps):
    stem = os.path.join(deps, re.sub(r"[^A-Za-z0-9._-]", "_", f"{name}-{ref}"))
    path = stem + ".tar.gz"
    if not os.path.exists(path):
        repo = stem + ".git"
        subprocess.run(["git", "init", "-q", "--bare", repo], check=True)
        subprocess.run(["git", "-C", repo, "fetch", "-q", "--depth", "1", url, ref], check=True)
        subprocess.run(["git", "-C", repo, "archive", "--format=tar.gz", f"--prefix={name}/",
                        "-o", path + ".part", "FETCH_HEAD"], check=True)
        os.replace(path + ".part", path)
    return path


SRC = None   # sherpa-onnx's source tree: archives in it are named relative to it


def cmake_path(local):
    """How CMake should name LOCAL: inside the source tree, relative to
    ${CMAKE_SOURCE_DIR} (sherpa-onnx's, also in nested projects), so the
    tree can be built wherever it is mounted (the SDK's sb2 maps /tmp)."""
    rel = os.path.relpath(local, SRC) if SRC else ".."
    return "${CMAKE_SOURCE_DIR}/" + rel if not rel.startswith("..") else local


def rewrite(cmake_file, prefix, local):
    text = open(cmake_file, encoding="utf-8").read()
    p = re.escape(prefix)
    for must in (rf'set\({p}_URL\s+"[^"]*"\)', rf'set\({p}_HASH\s+"[^"]*"\)'):
        if not re.search(must, text):
            sys.exit(f"sherpa-deps: {cmake_file} has no {must}")
    text = re.sub(rf'(set\({p}_URL\s+)"[^"]*"\)', lambda m: f'{m.group(1)}"{cmake_path(local)}")', text)
    text = re.sub(rf'(set\({p}_URL2\s*)(?:"[^"]*")?\)', r"\1)", text)
    text = re.sub(rf'(set\({p}_HASH\s+)"[^"]*"\)', lambda m: f'{m.group(1)}"SHA256={sha256(local)}")', text)
    # Copies sherpa-onnx would otherwise prefer ($HOME/Downloads, /tmp, ...).
    text = re.sub(r"set\(possible_file_locations[^)]*\)", "set(possible_file_locations)", text)
    open(cmake_file, "w", encoding="utf-8").write(text)


def repack(archive, edits):
    """The archive with the given (path inside it, prefix, local) rewritten."""
    tag = hashlib.sha256(repr(sorted(edits)).encode()).hexdigest()[:12]
    out = archive.removesuffix(".tar.gz") + f"-sailmaps-{tag}.tar.gz"
    if os.path.exists(out):
        return out
    work = out.removesuffix(".tar.gz")
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    with tarfile.open(archive) as t:
        t.extractall(work, filter="data")
    (top,) = os.listdir(work)
    for path, prefix, local in edits:
        rewrite(os.path.join(work, top, path), prefix, local)
    with tarfile.open(out + ".part", "w:gz") as t:
        t.add(os.path.join(work, top), arcname=top)
    os.replace(out + ".part", out)
    shutil.rmtree(work)
    return out


def main():
    global SRC
    if len(sys.argv) == 6 and sys.argv[1] == "--file":
        SRC = os.path.abspath(sys.argv[2])
        rewrite(sys.argv[3], sys.argv[4], os.path.abspath(sys.argv[5]))
        return
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    src, deps, table = sys.argv[1], os.path.abspath(sys.argv[2]), sys.argv[3]
    SRC = os.path.abspath(src)
    os.makedirs(deps, exist_ok=True)
    comps = {}
    for line in open(table, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        name, _spdx, url, ref, _files, _role, where = [f.strip() for f in line.split("|")]
        if where != "-":
            comps[name] = (url, ref, where.split())

    done = {}

    def archive(name):   # the component's archive, its nested ones rewritten
        if name not in done:
            url, ref, _ = comps[name]
            local = git_archive(name, url, ref, deps)
            edits = []
            for child, (_, _, places) in comps.items():
                for place in places:
                    if place.startswith(f"@{name}/"):
                        path, prefix = place[len(name) + 2:].rsplit(":", 1)
                        edits.append((path, prefix, archive(child)))
            done[name] = repack(local, edits) if edits else local
        return done[name]

    for name, (_url, ref, places) in comps.items():
        for place in places:
            if not place.startswith("@"):
                cmake, prefix = place.rsplit(":", 1)
                rewrite(os.path.join(src, "cmake", cmake), prefix, archive(name))
        print(f"  {name} {ref}")


if __name__ == "__main__":
    main()
