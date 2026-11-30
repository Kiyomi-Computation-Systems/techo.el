"""Apply mutants to scratch copies and run every create/upload check.

A mutant that survives all three entry points (scenarios + exploration in
each checker, and the 59 named tag tests) shows a property nobody checks.
"""
import shutil
import subprocess
import sys
from pathlib import Path

PLANS = Path(__file__).resolve().parents[4]
HERE = Path(__file__).resolve().parent
FILES = ("check-note-create.py", "check-note-upload.py", "check-tag-nodes.py", "tag_model.py",
         "check-incoming.py", "check-bootstrap.py")

MUTANTS = {
    # Create: refuse to adopt an advanced revision when a newer local save exists.
    "create-false-review-after-newer-save": ("check-note-create.py",
        "        if node.state == \"active\" and agrees:\n",
        "        if node.state == \"active\" and agrees and (msg.kind == \"201\" or node.revision == 1 or c.local == c.frozen):\n"),
    # Upload: a matching read is adopted only at exactly expected + 1; else reconcile.
    "upload-false-reconcile-past-next-revision": ("check-note-upload.py",
        "        if msg.kind == \"ok\" or agrees:\n",
        "        if msg.kind == \"ok\" or (agrees and msg.data.revision == self.attempt.expected + 1):\n"),
    # Upload: a matching read is adopted only when no newer local save exists.
    "upload-false-reconcile-with-newer-save": ("check-note-upload.py",
        "        if msg.kind == \"ok\" or agrees:\n",
        "        if msg.kind == \"ok\" or (agrees and self.generation == self.attempt.generation):\n"),
}


def run(directory, script, *args):
    r = subprocess.run([sys.executable, "-B", script, *args], cwd=directory,
                       capture_output=True, text=True, timeout=600)
    return r.returncode, (r.stdout + r.stderr).strip().splitlines()[-1:]


for name, (target, old, new) in MUTANTS.items():
    d = HERE / ("mut-" + name)
    if d.exists():
        shutil.rmtree(d)
    d.mkdir()
    for f in FILES:
        shutil.copy(PLANS / f, d / f)
    src = (d / target).read_text()
    assert src.count(old) == 1, (name, "anchor not found once")
    (d / target).write_text(src.replace(old, new))
    results = {s: run(d, s) for s in ("check-note-create.py", "check-note-upload.py", "check-tag-nodes.py")}
    survived = all(code == 0 for code, _ in results.values())
    print(f"{name}: {'SURVIVED' if survived else 'killed'}")
    for s, (code, tail) in results.items():
        print(f"    {s}: exit {code} {tail}")
