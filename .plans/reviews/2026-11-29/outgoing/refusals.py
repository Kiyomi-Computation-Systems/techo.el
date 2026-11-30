"""Definitive refusals have no transition in either machine.

Techo answers 400/413 (validation, judged before any job, so nothing is
written), 409 wrong_state (trashed node), 404 (purged node) on writes.
The models' servers only ever answer 201/412 (create) and ok/stale
(upload). This script feeds those answers to the real model clients.
"""
import sys
from dataclasses import replace
from pathlib import Path
from runpy import run_path

PLANS = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(PLANS))
C = run_path(str(PLANS / "check-note-create.py"))
U = run_path(str(PLANS / "check-note-upload.py"))


def show(label, thunk):
    try:
        print(label, "->", thunk())
    except Exception as e:  # noqa: BLE001
        print(label, "-> model has no transition:", type(e).__name__, e)


# --- Create: a frozen request the server refuses with 400 forever.
bad = C["Payload"](tags=("❤️",))  # emoji with U+FE0F: Techo 400s it
client, msg = C["Client"](uid=C["NOTE_ID"], phase="queued", local=bad).issue()
show("create 400 delivered", lambda: client.receive(replace(msg, kind="400", data=None)))
# The only other non-success path the machine has is restart/timeout, which
# replays the frozen payload. The user fixes the tag; the fix is never sent.
client = replace(client, live=None, local=replace(bad, tags=("heart",)))
for attempt in range(3):
    client, msg = client.issue()
    print(f"create retry {attempt + 1}: sends tags {msg.data.tags!r}; local is {client.local.tags!r}")
    client = replace(client, live=None)

# --- Upload: 409 wrong_state / 404 / 400 answers.
c0 = U["Client"]().save("A")
c1, put = c0.issue("put")
for kind in ("409", "404", "400"):
    show(f"upload {kind} delivered", lambda k=kind: c1.receive(U["Message"](k, put.token)))

# Realistic path to a trashed base: our PUT lands at 8, reply lost, another
# device trashes the node (revision 9, same content). The recovery GET agrees
# on text and tags, so the machine adopts revision 9 as base: it never looks
# at state. Version has no state field at all.
w = U["trace"]("save A", "dispatch", "serve 1", "drop 1")
trashed = U["Version"](9, "A", ("work",))       # state: trashed (not modelled)
w = replace(w, history=w.history + (trashed,), peer_wrote=True)
for e in ("recover", "serve 2", "deliver 2"):
    w = U["step"](w, e)
print("after recovery:", w.client.state, "base", w.client.base)
client = w.client.save("B")
client, put = client.issue("put")
print("next upload: PUT If-Match", put.data.expected, "-> Techo answers 409 wrong_state")
# Treat a 409 the only way the machine can (as a timeout -> recover GET).
for loop in range(4):
    client, get = client.issue("get")            # recover after the 409
    client, replay = client.receive(U["Message"]("read", get.token, trashed))
    print(f"loop {loop + 1}: GET rev {trashed.revision} == expected -> phase={client.phase},"
          f" replays PUT If-Match {replay.data.expected} -> 409 wrong_state again")
