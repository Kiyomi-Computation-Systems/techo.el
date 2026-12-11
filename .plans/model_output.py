"""Run a model once and keep what it printed, for check-records.py to reuse.

`make check-all` runs every exploration in `check-models`, and
check-records.py needs the same printed counts. A kept output is reused
only while every Python source a model could read is byte for byte what it
was when the model ran; otherwise the model runs again. The lists of
mutants and breakages are left out: a slice adds to them, and no model
reads them (check-model-output.py holds the models to that).

Usage: python3 -B model_output.py MODEL.py
"""

import hashlib
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
# Sources no model reads, so a change to one keeps every kept output.
LISTS = ('check-*-mutations.py', 'check-e2e-breakages.py')


def list_p(name):
    """Whether NAME is a list of mutants or breakages, which no model reads."""
    return any(Path(name).match(pattern) for pattern in LISTS)
KEPT = HERE / '.model-output'


def sources_hash(here=HERE):
    """One hash over the interpreter's version and HERE's sources but the lists."""
    digest = hashlib.sha256(sys.version.encode())
    for path in sorted(here.glob('*.py')):
        if list_p(path.name):
            continue
        digest.update(path.name.encode() + b'\0' + path.read_bytes() + b'\0')
    return digest.hexdigest()


def run(model, here=HERE, kept=None, echo=True):
    """Run MODEL, echo what it prints, and keep it if it passed. Return the text."""
    kept = here / '.model-output' if kept is None else kept
    before = sources_hash(here)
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
    if out.exists() and mark.exists() and mark.read_text() == sources_hash(here):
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
