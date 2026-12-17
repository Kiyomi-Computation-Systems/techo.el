"""Slice 0g: the bulk tag command, as a bounded model. Run with Python 3.10+.

One rename or removal of a tag across the account ([tags.md](tags.md), "The
bulk command"): `POST /v1/tags/rename` with `{"from","to"}`, or
`/v1/tags/remove` with `{"tag"}`, called again until an answer says `left` is
0 (the guide, "Rename or remove a tag"). The routes take no request ID and no
`If-Match`; a call sent twice is safe, so a lost reply is a call sent again.
The changed nodes reach the client as the feed's `tags` items (0h); the
command reads no node.

The model holds:

- the server: three nodes; one call changes CAP of the nodes that carry the
  old name and answers how many are left; a ghost of why each node holds
  the old name;
- the command's durable record: its frozen raw names, its phase, the live
  call's token, the calls sent since the person last resumed (the step
  budget), the final sweep owed, and whether the saves were rewritten,
  which happens with the first live 200;
- two node steps of ours queued before the command (0c's machines, abstract,
  operations.md H), each a local save that adds the old name, each request
  with its own ID: X, sent before the command, perhaps with a second copy
  out; Y, whose request was refused before it (its parent in the trash,
  say), so the loop does not wait for it. The person may retry either
  refused step at any time, while an old copy may still be in flight: the
  retry freezes a new request from the save as it is then, and the old one
  is a given-up ID that may land yet. Only one request of a step can land
  (they share an If-Match); a copy of one that landed is replayed, and the
  other's is a 412, after which the give-up rule finds which landed;
- a peer who adds the old name to node 0 or takes it off (`left` grows); a
  wire that loses, reorders and holds late copies, at most WIRE messages at
  once; a 500, 503, 401 or 404 for a call; a crash; resume and cancel.

The server takes the names on every call or refuses them on every call (a
400): one that takes them and then refuses them is not modelled.
"""

from collections import deque
from dataclasses import dataclass, replace
from typing import NamedTuple

OLD = "old"
TO = "New"                  # the new name as the person typed it: sent raw on every call
FOLD = {"New": "new"}       # the server's folding; the client never computes it
CAP = 1                     # nodes one call changes: "at most 500 ... but always changes one"
BUDGET = 3                  # calls sent between resumes
WIRE = 3                    # messages on the wire at once
LIVE = ("waiting", "ready", "calling", "stalled")   # phases that may still call
ENDS = ("finished", "refused", "cancelled")


class Msg(NamedTuple):
    kind: str           # call, answer, write, ack, nack
    token: int | str    # a call's token, or the write's name
    names: tuple = ()   # a call's frozen names
    status: int = 0     # an answer's
    left: int = -1      # an answer's: how many nodes still carry the name. What it changed is
                        # shown to the person and never summed (tags.md), so the model drops it.
    mark: int | None = None  # the restore mark (M1r2): a call's, the mark of the last sync; an answer's,
                             # the database's; None: none


@dataclass(frozen=True)
class Node:
    tags: frozenset
    why: str = ""       # ghost: who gave it the old name: initial, peer, X or Y


class Req(NamedTuple):
    rid: int            # its request ID, within its step
    tags: frozenset     # its raw tags, frozen
    carrier: bool = False   # durable: recorded before the loop finished, holding the old name (H)


@dataclass(frozen=True)
class Write:
    name: str
    node: int
    save: frozenset     # the local save's raw tags: what a new request is frozen from
    reqs: tuple         # every request of this step, by ID; the last is the live one
    state: str          # out, refused (the live one given up), done
    landed: int = 0     # ghost: the ID of the request the server applied, 0 for none
    known: bool = False     # the client knows which landed: an answer, a lookup or the feed

    @property
    def live(self):
        return self.reqs[-1]


@dataclass(frozen=True)
class Bulk:
    kind: str           # rename or remove
    names: tuple        # frozen at issue: (from, to) or (tag,), raw
    phase: str = "waiting"   # waiting, ready, calling, stalled, finished, refused, cancelled
    token: int = 0      # the live call
    tokens: int = 0     # tokens made
    sends: int = 0      # calls since the last resume
    owed: bool = False  # the final sweep (operations.md H); need not be durable (tags.md)
    why: str = ""       # stalled: budget, 401 or 404; refused: 400
    rewritten: bool = False  # the saves rewritten, with the first live 200
    synced: int | None = 0   # the mark of the last sync (M1r2): a call names no revision, so it carries it


@dataclass(frozen=True)
class World:
    nodes: tuple
    bulk: Bulk
    writes: tuple
    wire: tuple = ()    # a multiset, kept sorted: any message may go first
    refuses: bool = False   # this server refuses the names (a 400): one that takes less
    peers: int = 0
    drops: int = 0
    faults: int = 0
    crashes: int = 0
    resumes: int = 0
    cancels: int = 0
    refusals: int = 0
    retries: int = 0
    races: int = 0
    mark: int | None = 0    # the database's restore mark (M1r2); None: a server that shows none and checks none


class Bounds(NamedTuple):
    peers: int = 1
    drops: int = 1
    faults: int = 1
    crashes: int = 1
    resumes: int = 1
    cancels: int = 0
    refusals: int = 0    # copies of X the server refuses (409, not applied)
    retries: int = 1     # the person retries a refused step
    races: int = 1       # resends of a write while a copy of it is still out
    statuses: tuple = (500, 503, 401, 404)   # the faults a call may meet


def issue(kind, nodes, writes, refuses=False):
    """The person's command: names frozen raw. Nothing local is rewritten yet."""
    names = (OLD, TO) if kind == "rename" else (OLD,)
    wire = tuple(Msg("write", token(x)) for x in writes if x.state == "out")
    return World(nodes=nodes, bulk=Bulk(kind, names), writes=writes, wire=wire, refuses=refuses)


def seed(kind="rename", copies=1, refuses=False):
    nodes = (Node(frozenset({OLD}), "initial"), Node(frozenset()), Node(frozenset()))
    x = Write("X", 1, frozenset({OLD}), (Req(1, frozenset({OLD})),), "out")
    y = Write("Y", 2, frozenset({OLD}), (Req(1, frozenset({OLD})),), "refused")
    w = issue(kind, nodes, (x, y), refuses)
    return norm(replace(w, wire=w.wire * copies))


def token(x, rid=None):
    """A write's message token: its step and its request ID."""
    return f"{x.name}{rid or x.live.rid}"


def rewrite(w):
    """The rewrite (G2), in the transaction that takes the first live 200:
    every local save that adds the old name now holds the new one as typed,
    or not the old for a removal. A frozen request is never rewritten."""
    b = w.bulk
    new = frozenset({TO}) if b.kind == "rename" else frozenset()
    writes = tuple(replace(x, save=(x.save - {OLD}) | new) if OLD in x.save else x for x in w.writes)
    return replace(w, writes=writes, bulk=replace(b, rewritten=True))


def norm(w):
    return replace(w, wire=tuple(sorted(w.wire, key=repr)))


def remove(wire, m):
    i = wire.index(m)
    return wire[:i] + wire[i + 1:]


def put(t, i, v):
    return t[:i] + (v,) + t[i + 1:]


def write_of(w, name):
    return next(i for i, x in enumerate(w.writes) if x.name == name)


# ------------------------------------------------------------------ the client


def barrier(w):
    """H: a node step queued before the command that can still move holds its first call."""
    return any(x.state == "out" for x in w.writes)


def call(w):
    """Send the frozen names again, or stall when the budget is spent."""
    b = w.bulk
    if b.sends >= BUDGET:
        return replace(w, bulk=replace(b, phase="stalled", why="budget"))
    t = b.tokens + 1   # a call sent now runs after every landing the client knows of: no sweep is owed
    return replace(w, bulk=replace(b, phase="calling", token=t, tokens=t, sends=b.sends + 1, owed=False),
                   wire=w.wire + (Msg("call", t, b.names, mark=b.synced),))


def dispatch(w):
    b = w.bulk
    if b.phase == "ready" or b.phase == "waiting" and not barrier(w):
        return call(w)
    return None


def timeout(w):
    """No answer: the call may have run or not; it is sent again, the same."""
    if w.bulk.phase == "calling":
        return call(replace(w, bulk=replace(w.bulk, phase="ready")))
    return None


def on_answer(w, m):
    b = w.bulk
    w = replace(w, wire=remove(w.wire, m))
    if b.phase != "calling" or m.token != b.token:
        return w                                   # a retired call's answer: nothing
    if m.mark is not None and b.synced is not None and (m.mark != b.synced or m.status == 412):
        # The restore mark (M1r2): another mark, or a 412 restored, means the database was restored. The
        # answer settles nothing: the call goes again with the new mark, as a call always may.
        return replace(w, bulk=replace(b, phase="ready", synced=m.mark))
    if m.status == 200:
        if not b.rewritten:
            w = rewrite(w)
            b = w.bulk
        if m.left > 0 or b.owed:
            return replace(w, bulk=replace(b, phase="ready", owed=False))
        # Finished: every request of ours recorded now that holds the old name is a carrier.
        writes = tuple(replace(x, reqs=tuple(q._replace(carrier=True) if OLD in q.tags else q for q in x.reqs))
                       for x in w.writes)
        return replace(w, bulk=replace(b, phase="finished"), writes=writes)
    if m.status == 400:
        return replace(w, bulk=replace(b, phase="refused", why="400"))
    if m.status in (401, 404):
        return replace(w, bulk=replace(b, phase="stalled", why=str(m.status)))
    return replace(w, bulk=replace(b, phase="ready"))   # 500 may have run, 503 did not: call again


def applied(w, name, rid):
    """Request RID of a write of ours applied, and the client is told: its
    answer, a replay, the give-up rule's lookup or the feed. A carrier's, while a call
    is out or after the loop finished, owes one more call (operations.md
    H): the call out cannot finish the loop, and a finished loop calls again."""
    i = write_of(w, name)
    x, b = w.writes[i], w.bulk
    if x.known:
        return w
    w = replace(w, writes=put(w.writes, i, replace(x, state="done", known=True)))
    q = x.reqs[rid - 1]
    if OLD in q.tags and b.phase == "calling":
        b = replace(b, owed=True)
    elif OLD in q.tags and b.phase == "finished" and q.carrier:
        b = replace(b, phase="ready")
    return replace(w, bulk=b)


def crash(w):
    """The record is durable; the live call is retired and called again. A
    restart is no resume: the count stays."""
    b = w.bulk
    return replace(w, bulk=replace(b, phase="ready" if b.phase == "calling" else b.phase, token=0),
                   crashes=w.crashes + 1)


# ------------------------------------------------------------------ the server


def serve_call(w, m, status=200):
    w = replace(w, wire=remove(w.wire, m))
    if w.refuses:
        return replace(w, wire=w.wire + (Msg("answer", m.token, status=400),))
    if status in (401, 503):
        return replace(w, wire=w.wire + (Msg("answer", m.token, status=status),))
    if w.mark is not None and m.mark is not None and m.mark != w.mark:
        # A mark not the database's: a 412 restored, nothing changed; it shows the database's mark.
        return replace(w, wire=w.wire + (Msg("answer", m.token, status=412, mark=w.mark),))
    if status == 404:
        return replace(w, wire=w.wire + (Msg("answer", m.token, status=status, mark=w.mark),))
    old, new = m.names[0], (FOLD.get(m.names[1], m.names[1]) if len(m.names) == 2 else None)
    carriers = [i for i, n in enumerate(w.nodes) if old in n.tags]
    nodes = w.nodes
    for i in carriers[:CAP]:
        tags = nodes[i].tags - {old} | ({new} if new else set())
        nodes = put(nodes, i, Node(frozenset(tags)))
    left = len(carriers) - min(CAP, len(carriers))
    shown = w.mark if status == 200 else None    # a 500 shows no mark
    return replace(w, nodes=nodes, wire=w.wire + (Msg("answer", m.token, status=status, left=left, mark=shown),))


def serve_write(w, m):
    """Our write carries a request ID (0c): a copy of one that landed is
    replayed, changing nothing; the requests of one step share an If-Match,
    so once one landed another's copy is a 412."""
    i, rid = write_of(w, m.token[0]), int(m.token[1:])
    x = w.writes[i]
    w = replace(w, wire=remove(w.wire, m))
    if x.landed == rid:
        return replace(w, wire=w.wire + (Msg("ack", m.token),))
    if x.landed:
        return replace(w, wire=w.wire + (Msg("stale", m.token),))
    stored = frozenset(FOLD.get(t, t) for t in x.reqs[rid - 1].tags)
    node = Node(stored, x.name) if OLD in stored else Node(stored)
    return replace(w, nodes=put(w.nodes, x.node, node), writes=put(w.writes, i, replace(x, landed=rid)),
                   wire=w.wire + (Msg("ack", m.token),))


# ------------------------------------------------------------------ transitions


def edges(w, bounds=Bounds()):
    for label, v in moves(w, bounds):
        yield label, norm(v)


def moves(w, bounds):
    b = w.bulk
    room = len(w.wire) < WIRE
    # The client.
    if room:
        v = dispatch(w)
        if v is not None:
            yield "dispatch" if v.bulk.phase == "calling" else "stall", v
        v = timeout(w)
        if v is not None:
            yield "timeout", v
    if b.phase == "stalled" and w.resumes < bounds.resumes:
        yield "resume", replace(w, bulk=replace(b, phase="ready", sends=0, why=""), resumes=w.resumes + 1)
    if b.phase not in ("refused", "cancelled") and w.cancels < bounds.cancels:
        yield "cancel", replace(w, bulk=replace(b, phase="cancelled"), cancels=w.cancels + 1)
    if w.crashes < bounds.crashes:
        yield "crash", crash(w)
    for x in w.writes:
        i = write_of(w, x.name)
        if x.state == "refused" and room and w.retries < bounds.retries:
            # A new request, with a new ID, frozen from the save as it is now. A copy of the old
            # one may still be in flight: it is a given-up ID that may land yet.
            y = replace(x, reqs=x.reqs + (Req(len(x.reqs) + 1, x.save),), state="out")
            yield f"retry {x.name}", replace(w, writes=put(w.writes, i, y), wire=w.wire + (Msg("write", token(y)),),
                                             retries=w.retries + 1)
        answered = any(m.kind in ("ack", "stale") and m.token[0] == x.name for m in w.wire)
        if x.landed and not x.known and not answered:
            yield f"learn {x.name}", applied(w, x.name, x.landed)  # the give-up rule, a lookup or the feed (0h)
        out = any(m.kind == "write" and m.token == token(x) for m in w.wire)
        if x.state == "out" and room and (not out or w.races < bounds.races):
            # A timeout: the live request again, the same ID, landed or not; while a copy is
            # still out, at most RACES times.
            yield f"resend {x.name}", replace(w, wire=w.wire + (Msg("write", token(x)),), races=w.races + out)
    # The wire: serve, deliver, lose.
    for m in dict.fromkeys(w.wire):
        if m.kind == "call":
            yield f"serve {m.token}", serve_call(w, m)
            if w.faults < bounds.faults:
                for status in bounds.statuses:
                    yield f"serve {m.token} {status}", replace(serve_call(w, m, status), faults=w.faults + 1)
        elif m.kind == "answer":
            yield f"deliver {m.token}", on_answer(w, m)
        elif m.kind == "write":
            yield f"serve {m.token}", serve_write(w, m)
            x = w.writes[write_of(w, m.token[0])]
            if w.refusals < bounds.refusals and x.name == "X" and not x.landed:
                yield f"refuse {m.token}", replace(w, wire=remove(w.wire, m) + (Msg("nack", m.token),),
                                                   refusals=w.refusals + 1)
        elif m.kind == "ack":
            yield f"deliver {m.token}", applied(replace(w, wire=remove(w.wire, m)), m.token[0], int(m.token[1:]))
        elif m.kind == "stale":
            # Another request of this step landed; the give-up rule's lookup says which.
            x = w.writes[write_of(w, m.token[0])]
            yield f"deliver {m.token} 412", applied(replace(w, wire=remove(w.wire, m)), x.name, x.landed)
        elif m.kind == "nack":
            i = write_of(w, m.token[0])
            x = w.writes[i]
            live = int(m.token[1:]) == x.live.rid and not x.known
            yield f"deliver {m.token} 409", replace(w, wire=remove(w.wire, m), writes=put(
                w.writes, i, replace(x, state="refused") if live else x))   # given up: a copy may still land
        if w.drops < bounds.drops:
            yield f"drop {m.kind} {m.token}", replace(w, wire=remove(w.wire, m), drops=w.drops + 1)
    # A peer.
    if w.peers < bounds.peers:
        n = w.nodes[0]
        if OLD in n.tags:
            yield "peer remove", replace(w, nodes=put(w.nodes, 0, Node(n.tags - {OLD})), peers=w.peers + 1)
        else:
            yield "peer add", replace(w, nodes=put(w.nodes, 0, Node(n.tags | {OLD}, "peer")), peers=w.peers + 1)


def settled(w):
    """The loop finished with nothing owed, and every write of ours is
    settled: none can still land, and the client knows each that did."""
    return (w.bulk.phase == "finished" and not w.bulk.owed
            and all(x.state in ("done", "refused") and (x.known or not x.landed) for x in w.writes)
            # What only the model knows (landed, the wire): a drain criterion, not the client's rule.
            and not any(m.kind == "write" for m in w.wire))


def sound(w):
    """What the command promises once settled: the old name is left only
    where a peer gave it after the call whose answer finished the loop. The
    loop finishes only on its live call's answer of left 0 (check), so a
    peer's is after that call; the node held before, and ours, are not."""
    return all(OLD not in n.tags or n.why == "peer" for n in w.nodes)


# ------------------------------------------------------------------ checks


def check(before, label, after):
    """Safety on every transition."""
    b, a = before.bulk, after.bulk
    new_calls = [m for m in after.wire if m.kind == "call" and m not in before.wire]
    for m in new_calls:
        assert m.names == b.names == a.names, "bulk: every call sends the names frozen at issue"
        assert b.phase in ("waiting", "ready", "calling"), "bulk: no call once refused, cancelled, finished or stalled"
        assert m.token == a.token > b.token, "bulk: each call is a new live token"
    if new_calls and b.tokens == 0:
        assert not barrier(before), "H: the first call waits for the node steps queued before it that can move"
    assert a.sends <= BUDGET, "bulk: the step budget bounds the calls between resumes"
    if label == "crash":
        assert (a.names, a.kind, a.sends, a.tokens) == (b.names, b.kind, b.sends, b.tokens), \
            "bulk: a crash keeps the record and the count"
        assert a.phase == ("ready" if b.phase == "calling" else b.phase), \
            "bulk: a crash keeps the phase; only a call that was out is called again"
    if a.sends < b.sends:
        assert label == "resume", "bulk: only the person's resume resets the count"
    if label == "resume":
        assert b.phase == "stalled", "bulk: a resume is from a stall only"
    if not a.rewritten:
        assert all(OLD in x.save for x in after.writes), "bulk: no save is rewritten before the first live 200"
    if after.refuses:
        assert not any(TO in x.save for x in after.writes), "bulk: a refused command leaves no save holding to"
    if a.rewritten and not b.rewritten:
        m = next(m for m in before.wire if m not in after.wire)
        assert m.kind == "answer" and m.token == b.token and m.status == 200 and b.phase == "calling", \
            "bulk: the rewrite comes with the live call's first 200"
    if a.phase == "finished" and b.phase != "finished":
        m = next(m for m in before.wire if m not in after.wire)
        assert m.kind == "answer" and m.token == b.token and m.status == 200 and m.left == 0 and not b.owed, \
            "bulk: finished only on the live call's answer of left 0, nothing owed"
    if label.startswith("deliver ") and label.split()[1].isdigit():
        m = next(m for m in before.wire if m not in after.wire)
        if m.token != b.token or b.phase != "calling":
            assert a == b and after.writes == before.writes, "bulk: a retired call's answer changes nothing"
    if b.phase in ("refused", "cancelled"):
        assert a.phase == b.phase and not new_calls, "bulk: a refused or cancelled command sends nothing more"
    if label == "resume":
        assert a.sends == 0, "bulk: a resume resets the count"
    if a.phase == "stalled":
        assert a.why in ("budget", "401", "404"), "bulk: a stall says why"
    if a.phase == "refused":
        assert a.why == "400", "bulk: only a 400 refuses"


QUIET = Bounds(0, 0, 0, 0, 0, 0, 0, 0, 0, ())


def drain(w, limit=64, memo=None):
    """No more peers, losses, faults or crashes: deliver everything, in order,
    resume a stall. Returns the end state; fails if none is reached. MEMO
    maps a state already drained to its end."""
    memo = {} if memo is None else memo
    path = []
    for _ in range(limit):
        if w in memo:
            end = memo[w]
            break
        path.append(w)
        if settled(w) or w.bulk.phase in ("refused", "cancelled"):
            end = w
            break
        w = drain_step(w)
    else:
        raise AssertionError("bulk: the drain did not end")
    for v in path:
        memo[v] = end
    return end


def drain_step(w):
    """The quiet scheduler's one step: a stall resumed; else the first of
    sending, serving, delivering, learning, resending, calling; else a timeout."""
    b = w.bulk
    if b.phase == "stalled":
        return replace(w, bulk=replace(b, phase="ready", sends=0, why=""))
    options = dict(edges(w, QUIET))
    order = ([f"serve {m.token}" for m in w.wire if m.kind in ("call", "write")]
             + [f"deliver {m.token}" + {"nack": " 409", "stale": " 412"}.get(m.kind, "")
                for m in w.wire if m.kind in ("answer", "ack", "nack", "stale")]
             + [f"learn {x.name}" for x in w.writes] + [f"resend {x.name}" for x in w.writes]
             + ["dispatch", "stall"])
    nxt = next((label for label in order if label in options), None)
    if nxt is None and "timeout" in options:
        nxt = "timeout"
    if nxt is None:
        raise AssertionError(f"bulk: the drain is stuck in {b.phase}")
    check(w, nxt, options[nxt])
    return options[nxt]


def explore(start, bounds):
    seen, queue, transitions = {start}, deque([start]), 0
    ends, memo = {}, {}
    while queue:
        w = queue.popleft()
        end = drain(w, memo=memo)
        if end.bulk.phase == "finished":
            assert sound(end), "bulk: a settled command leaves the old name only where a peer gave it after"
        ends[end.bulk.phase] = ends.get(end.bulk.phase, 0) + 1
        if settled(w):
            assert sound(w), "bulk: a settled command leaves the old name only where a peer gave it after"
        for label, v in edges(w, bounds):
            check(w, label, v)
            transitions += 1
            if v not in seen:
                seen.add(v)
                queue.append(v)
    return len(seen), transitions, ends


SEEDS = (
    ("Rename: X sent before it with the old name; Y refused before it, retried at any time; "
     "a peer, a loss, a 500, 503 or 401, a crash", seed("rename"), Bounds(races=0, statuses=(500, 503, 401))),
    ("Removal, the same, without the fault and the crash", seed("remove"), Bounds(faults=0, crashes=0, races=0)),
    ("Rename, X with a second copy out, one refused, retried while the copy is out; a peer, a loss and a "
     "resend racing a copy", seed("rename", copies=2), Bounds(faults=0, crashes=0, refusals=1)),
    ("Rename on a server that refuses the names; a loss, a crash and cancel",
     seed("rename", refuses=True), Bounds(peers=0, faults=0, cancels=1, races=0)),
    ("Rename, cancelled at any point; a peer, a loss, a 404", seed("rename"),
     Bounds(crashes=0, cancels=1, races=0, statuses=(404,))),
)


def main():
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    for name, start, bounds in SEEDS:
        states, transitions, ends = explore(start, bounds)
        shown = ", ".join(f"{n:,} {phase}" for phase, n in sorted(ends.items()))
        print(f"{name}: {states:,} distinct states, {transitions:,} transitions; every state drains "
              f"({shown}); all checks passed.")
    print(f"Bounds: 3 nodes, 1 node changed a call, {BUDGET} calls between the person's resumes, at most {WIRE} "
          "messages on the wire, a resend racing a copy of itself at most once, one retry; each exploration runs "
          "to a fixpoint, with no depth cut; every state drained within 64 steps.")


if __name__ == "__main__":
    main()
