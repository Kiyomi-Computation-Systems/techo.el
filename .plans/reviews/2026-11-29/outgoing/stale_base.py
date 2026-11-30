"""Counterexample: upload recovery hands reconciliation a stale base.

Our PUT lands at revision 8, its reply is lost, then another device
reverts the node (an edit back to the original text, or a restore of
revision 7). Recovery GET sees revision 9 differing from the attempt, so
the machine reconciles with base = revision 7. The pure merge then
re-applies our change and silently discards the other device's revert.
"""
import sys
from dataclasses import replace
from pathlib import Path
from runpy import run_path

PLANS = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(PLANS))
from tag_model import Content, reconcile  # noqa: E402

U = run_path(str(PLANS / "check-note-upload.py"))
Version = U["Version"]


def peer_write(w, text, tags):
    head = w.history[-1]
    return replace(w, history=w.history + (Version(head.revision + 1, text, tags),), peer_wrote=True)


def case(name, events_before, peer, events_after):
    w = U["trace"](*events_before)
    w = peer_write(w, *peer)
    for e in events_after:
        w = U["step"](w, e)
    c = w.client
    print(f"--- {name}")
    print("server history:", w.history)
    print("client phase:", c.phase, "| base:", c.base, "| attempt:", (c.attempt.text, c.attempt.tags))
    print("local:", (c.local, c.tags), "| remote observed:", c.conflict)
    stale = reconcile(Content(c.base.text, c.base.tags), Content(c.local, c.tags),
                      Content(c.conflict.text, c.conflict.tags))
    landed = w.history[-2]  # revision 8: our write, retrievable as /revisions/8
    true = reconcile(Content(landed.text, landed.tags), Content(c.local, c.tags),
                     Content(c.conflict.text, c.conflict.tags))
    print("merge with machine's base (rev %d):" % c.base.revision, stale)
    print("merge with true base (rev %d):    " % landed.revision, true)
    print("peer's change survives?", stale == Content(c.conflict.text, c.conflict.tags))


# 1. Prose: we write A, reply lost; peer restores the original text.
case("prose revert after lost reply",
     ("save A", "dispatch", "serve 1", "drop 1"),
     ("original", ("work",)),
     ("recover", "serve 2", "deliver 2"))

# 2. Tags: we clear tags, reply lost; peer re-adds the base tag.
case("tag re-add after lost reply",
     ("tags clear", "dispatch", "serve 1", "drop 1"),
     ("original", ("work",)),
     ("recover", "serve 2", "deliver 2"))
