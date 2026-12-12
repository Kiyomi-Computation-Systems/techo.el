"""Run a model once and keep what it printed, for check-records.py to reuse.

`make check-all` runs every exploration in `check-models`, and
check-records.py needs the same printed counts. A kept output is reused
only while the model's own sources are byte for byte what they were when it
ran; otherwise the model runs again. Its sources are its file and every
Python file beside it that it names, and those they name: an `import`, or
a file name as `run_path` takes. A change to the records check, the trace
export or a list of mutants names no model, so it keeps every output; no
model finds a source any other way (check-model-output.py holds them to
that).

Usage: python3 -B model_output.py MODEL.py
"""

import hashlib
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
# Sources no model may name: a slice adds to them.
LISTS = ('check-*-mutations.py', 'check-e2e-breakages.py')


def list_p(name):
    """Whether NAME is a list of mutants or breakages, which no model reads."""
    return any(Path(name).match(pattern) for pattern in LISTS)
KEPT = HERE / '.model-output'


def names_p(text, path):
    """Whether TEXT names the Python file PATH: its file name, or an import of it."""
    return (path.name in text
            or re.search(rf'^\s*(?:from|import)\s+{re.escape(path.stem)}\b', text, re.M) is not None)


def sources(model, here=HERE):
    """MODEL's file and every Python file in HERE it names, and those they name."""
    found, waiting = {}, [here / model]
    others = sorted(here.glob('*.py'))
    while waiting:
        path = waiting.pop()
        if path.name in found or not path.exists():
            continue
        found[path.name] = path.read_bytes()
        text = found[path.name].decode(errors='replace')
        waiting.extend(other for other in others if other.name not in found and names_p(text, other))
    return found


def sources_hash(model, here=HERE):
    """One hash over the interpreter's version and MODEL's sources."""
    digest = hashlib.sha256(sys.version.encode())
    for name, content in sorted(sources(model, here).items()):
        digest.update(name.encode() + b'\0' + content + b'\0')
    return digest.hexdigest()


def run(model, here=HERE, kept=None, echo=True):
    """Run MODEL, echo what it prints, and keep it if it passed. Return the text."""
    kept = here / '.model-output' if kept is None else kept
    before = sources_hash(model, here)
    process = subprocess.Popen([sys.executable, '-B', str(here / model)], stdout=subprocess.PIPE, text=True)
    lines = []
    for line in process.stdout:
        lines.append(line)
        if echo:
            sys.stdout.write(line)
            sys.stdout.flush()
    status = process.wait()
    if status:
        raise subprocess.CalledProcessError(status, model)
    text = ''.join(lines)
    # The hash is the one taken before the run: a source edited meanwhile no
    # longer matches it, so that output is never reused.
    kept.mkdir(exist_ok=True)
    (kept / (model + '.out')).write_text(text)
    (kept / (model + '.hash')).write_text(before)
    return text


def reuse(model, here=HERE, kept=None):
    """Return MODEL's kept output if the sources are unchanged since, else None."""
    kept = here / '.model-output' if kept is None else kept
    out, mark = kept / (model + '.out'), kept / (model + '.hash')
    if out.exists() and mark.exists() and mark.read_text() == sources_hash(model, here):
        return out.read_text()
    return None


def output(model, here=HERE, kept=None):
    """MODEL's printed text: the kept one when it is still true, else a fresh run."""
    text = reuse(model, here, kept)
    return run(model, here, kept, echo=False) if text is None else text


if __name__ == '__main__':
    try:
        run(sys.argv[1])
    except subprocess.CalledProcessError as error:
        raise SystemExit(error.returncode)
