"""Run candidate mutants of feed_model.py against the 24 named cases, in scratch copies."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SOURCE = (HERE / "feed_model.py").read_text()

MUTANTS = [
    ("snapshot-ge-on-page", "if body is None or head.snapshot > body.answer_revision:",
     "if body is None or head.snapshot >= body.answer_revision:"),
    ("snapshot-ge-on-body", "if body.id in heads and heads[body.id].snapshot > body.answer_revision:",
     "if body.id in heads and heads[body.id].snapshot >= body.answer_revision:"),
    ("older-body-overwrites-newer", "if body.id in bodies and bodies[body.id].answer_revision > body.answer_revision:\n        return client",
     "if False:\n        return client"),
    ("purged-reappear-allowed", "if item.id in purged:\n            raise ValueError(\"purged identity reappeared without rebuild\")",
     "if False:\n            raise ValueError(\"purged identity reappeared without rebuild\")"),
    ("cursor-shape-unchecked", "if (not isinstance(page.cursor, str) or len(page.cursor) != 48",
     "if (False and not isinstance(page.cursor, str) or False and len(page.cursor) != 48"),
    ("seq-above-latest-accepted", "if seq > page.latest_seq or (not sequences and seq != page.latest_seq):",
     "if False:"),
    ("empty-page-cursor-change-accepted", "if not sequences and client.cursor is not None and page.cursor != after:",
     "if False:"),
    ("purge-keeps-body-need", "body_needed.discard(item.id)\n            links_needed.discard(item.id)",
     "links_needed.discard(item.id)"),
    ("purge-keeps-links-need", "links_needed.discard(item.id)\n            purged.add(item.id)",
     "purged.add(item.id)"),
    ("refresh-reintroduces-purged-target", "current.update(edge for edge in edges if edge[2] not in client.purged)",
     "current.update(edges)"),
    ("refresh-revives-purged-source", "if requested_seq != client.seq or source in client.purged:",
     "if requested_seq != client.seq:"),
    ("refresh-wrong-source-accepted", "if any(edge[0] != source for edge in edges):",
     "if False:"),
    ("rebuild-keeps-purged", "return Client(local=client.local, quarantine=client.quarantine + (recovery,),",
     "return Client(local=client.local, purged=client.purged, quarantine=client.quarantine + (recovery,),"),
    ("rebuild-keeps-obligations", "return Client(local=client.local, quarantine=client.quarantine + (recovery,),",
     "return Client(local=client.local, body_needed=client.body_needed, links_needed=client.links_needed, quarantine=client.quarantine + (recovery,),"),
    ("caught-up-off-by-two", "caught_up=not page.items or seq >= page.latest_seq",
     "caught_up=not page.items or seq + 2 >= page.latest_seq"),
    ("stale-need-not-cleared", "        else:\n            body_needed.discard(item.id)\n",
     "        else:\n            pass\n"),
    ("snapshot-identity-unchecked", "if item.node.id != item.id or not 0 < item.node.snapshot <= item.node.revision:",
     "if False:"),
    ("first-meeting-includes-create", 'if item.id not in heads and item.op != "create":',
     'if item.id not in heads:'),
    ("null-node-drops-only-out-edges", "edges = {edge for edge in edges if item.id not in (edge[0], edge[2])}",
     "edges = {edge for edge in edges if item.id != edge[0]}"),
    ("purge-target-edge-kept-in-page", 'if item.op == "link" and target not in purged:',
     'if item.op == "link":'),
]


def run(directory):
    return subprocess.run([sys.executable, "-B", str(directory / "check-feed-contract.py")],
                          capture_output=True, text=True, cwd=directory)


def main():
    with tempfile.TemporaryDirectory(dir=HERE, prefix="mut-") as temp:
        directory = Path(temp)
        shutil.copy2(HERE / "check-feed-contract.py", directory)
        target = directory / "feed_model.py"
        for label, old, new in MUTANTS:
            if SOURCE.count(old) != 1:
                print(f"ANCHOR? {label} ({SOURCE.count(old)})")
                continue
            target.write_text(SOURCE.replace(old, new, 1))
            result = run(directory)
            out = result.stdout + result.stderr
            if "Error" in out and "SyntaxError" in out:
                print(f"SYNTAX {label}")
            elif result.returncode == 0:
                print(f"SURVIVED {label}")
            else:
                failed = [l for l in out.splitlines() if l.startswith(("FAIL:", "ERROR:"))]
                print(f"killed {label}: {failed}")


if __name__ == "__main__":
    main()
