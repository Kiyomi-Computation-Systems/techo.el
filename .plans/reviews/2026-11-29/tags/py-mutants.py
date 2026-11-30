"""Run reviewer mutants of tag_model.py against the whole named suite and explorations."""
import shutil, subprocess, sys
from pathlib import Path

S = Path(__file__).resolve().parent / "py"
MUTANTS = [
    ("cap-on-input-union", "tag_model.py",
     'return Review("tag-cap") if len(result) > 50 else result',
     'return Review("tag-cap") if len(l | r) > 50 else result'),
    ("server-sorts-descending", "tag_model.py",
     'return tuple(sorted({oracle.get(name, name) for name in raw}))',
     'return tuple(sorted({oracle.get(name, name) for name in raw}, reverse=True))'),
    ("unverified-passes-raw-when-remote-unchanged", "tag_model.py",
     '    if tags == UNVERIFIED or base.tags is None:\n',
     '    if tags == UNVERIFIED and remote.tags == base.tags and base.tags is not None:\n'
     '        return Content(text, base.tags)\n'
     '    if tags == UNVERIFIED or base.tags is None:\n'),
    ("prose-review-loses-to-tag-review", "tag_model.py",
     '    else:\n        return Review("prose")\n',
     '    else:\n        text = None\n'),
]
CHECKS = [["check-tag-nodes.py"], ["check-note-upload.py"], ["check-note-create.py"]]

for name, file, old, new in MUTANTS:
    work = S.parent / ("mut-" + name)
    if work.exists():
        shutil.rmtree(work)
    shutil.copytree(S, work)
    src = (work / file).read_text()
    assert src.count(old) == 1, name
    (work / file).write_text(src.replace(old, new, 1))
    results = []
    for check in CHECKS:
        r = subprocess.run([sys.executable, "-B", check[0]], cwd=work, capture_output=True, text=True, timeout=600)
        tail = (r.stdout + r.stderr).strip().splitlines()[-1:] or [""]
        results.append((check[0], r.returncode, tail[0][:90]))
    killed = any(code != 0 for _, code, _ in results)
    print(("KILLED  " if killed else "SURVIVED"), name)
    for row in results:
        print("   ", row)
