"""Slice 0h: the incoming machine, as a bounded model. Run with Python 3.10+.

The client is feed_model.py, the pure core incoming.md designs; this file
is the world around it: a server that keeps the guide's promises, a wire,
peers, restores and faults, and a cut-down stand-in for one node's
outgoing machine (note-upload.md), enough to send writes of ours, take
their answers, merge after a 412 and settle after a rebuild.

The server holds two nodes, `a` and `b`, and an edge `a -> b` made before
the feed (its row's `link` is null), the change rows, the request IDs, a
copy of every content revision, the history of every version of the
current lineage, and every version any lineage ever held (the oracle's
ghosts). A node's place (state and parent) is kept apart from its content:
no copy keeps it. The server answers a page from a cursor it made (its own
text, never read by the client), a node read, a links read, our PUT with
its request ID, the lookup and a copy read, as the guide says. Peers write
a node's content or its tags, archive or move it (a new revision, the
content kept), link and unlink `a -> b`, and purge a node. A backup may be
taken; later the server may be restored from it the way `techo restore`
does (every older cursor gets a 410), or by a file swapped in by hand (a
cursor expires only if its newest row is gone or changed: the guide's
"What a restore can still hide"), or upgraded to a new cursor format
(every older cursor gets one 410; nothing is lost). `updated` comes from a
clock that never goes back. A node read may answer a 404 for a node that
is there (a proxy's, say), once.

The wire loses and reorders messages, holding at most WIRE at once; the
client times out a request whose message and answer are both gone, and may
crash, losing what is in flight but not its durable record. One page
request is out at a time.

Every transition is checked. Every state is explored to the depth given,
then drained: no more peers, restores or faults, every message delivered,
the client's own work done and a timer poll whenever a poll would teach it
something. The end is checked: the DRAIN property (incoming.md).
"""

from collections import Counter
from dataclasses import replace
from pathlib import Path
from runpy import run_path
from typing import NamedTuple

HERE = Path(__file__).resolve().parent
F = run_path(str(HERE / "feed_model.py"))
Client, Head, Body, Item, Page, Base = F["Client"], F["Head"], F["Body"], F["Item"], F["Page"], F["Base"]
NO_LINK = F["NO_LINK"]

LIMIT = 2      # items a page
WIRE = 3       # messages on the wire at once
NODES = ("a", "b")
EDGE = ("a", "m", "b")
HOME = ("active", "top")      # a node's first place: its state and its parent


# ---- the server


class SNode(NamedTuple):
    revision: int
    updated: int
    snapshot: int
    content: str
    tags: str
    place: tuple


class Row(NamedTuple):
    op: str
    id: str
    revision: int
    request: object
    link: object
    created: int


class Server(NamedTuple):
    nodes: tuple          # ((id, SNode),) for the living
    purged: frozenset
    edges: frozenset
    rows: tuple
    copies: frozenset     # (id, revision, (content, tags))
    ids: tuple            # (request, id, revision)
    history: frozenset    # (id, revision, updated, content, tags, place, request): this lineage
    ever: frozenset       # the same, for every lineage the server ever held
    mark: int             # the restore mark (techo restore changes it)
    fmt: int              # the cursor format
    clock: int
    breaks: int           # ghost: restores and swaps that changed what the server held
    shows: bool = True    # it shows the mark on its answers and checks a write's (M1r2); False: a server
    #                       before the mark, or a proxy that strips it: the guide's "not covered"


def node_of(s, n):
    return dict(s.nodes).get(n)


def head(s, n):
    x = node_of(s, n)
    return Head(n, x.revision, x.updated, x.snapshot, (x.tags, x.place))


def cursor(s, resume):
    newest = len(s.rows)
    digest = s.rows[-1].created if s.rows else 0
    return f"c{s.fmt}.{s.mark}.{resume}.{newest}.{digest}" + "=" * (16 * s.fmt)


def verdict(s, after):
    """The seq a page resumes after, or None for the 410: the rule of this
    build's `cursor-verdict` (feed.sls)."""
    if after is None:
        return 0
    fmt, mark, resume, newest, digest = (int(p) for p in after.rstrip("=")[1:].split("."))
    if fmt != s.fmt or mark != s.mark or newest > len(s.rows):
        return None
    if newest == 0:
        return resume if digest == 0 else None
    return resume if s.rows[newest - 1].created == digest else None


def serve_page(s, after):
    resume = verdict(s, after)
    if resume is None:
        return ("410",)
    rows = s.rows[resume:resume + LIMIT]
    items = tuple(Item(resume + 1 + i, r.op, r.id, r.revision,
                       head(s, r.id) if node_of(s, r.id) else None, r.link, r.request)
                  for i, r in enumerate(rows))
    out = cursor(s, resume + len(items)) if items or after is None else after
    return ("ok", Page(out, len(s.rows), items))


def bump(s, n, op, content=None, tags=None, place=None, request=None):
    """A write of N: its revision up by one, a row, a copy if content."""
    x = node_of(s, n)
    clock, revision = s.clock + 1, x.revision + 1
    content = x.content if content is None else content
    tags = x.tags if tags is None else tags
    place = x.place if place is None else place
    snapshot = revision if op == "update" else x.snapshot
    nodes = dict(s.nodes)
    nodes[n] = SNode(revision, clock, snapshot, content, tags, place)
    version = (n, revision, clock, content, tags, place, request)
    return s._replace(nodes=tuple(sorted(nodes.items())),
                      copies=s.copies | ({(n, revision, (content, tags))} if snapshot == revision else set()),
                      rows=s.rows + (Row(op, n, revision, request, NO_LINK, clock),),
                      history=s.history | {version}, ever=s.ever | {version}, clock=clock,
                      ids=s.ids + (((request, n, revision),) if request else ()))


def link_row(s, op):
    clock = s.clock + 1
    edges = s.edges | {EDGE} if op == "link" else s.edges - {EDGE}
    return s._replace(rows=s.rows + (Row(op, "a", node_of(s, "a").revision, None, ("m", "b"), clock),),
                      edges=edges, clock=clock)


def purge(s, n):
    """DELETE: the node, its copies and every link to or from it go."""
    x = node_of(s, n)
    clock = s.clock + 1
    nodes = dict(s.nodes)
    del nodes[n]
    return s._replace(nodes=tuple(sorted(nodes.items())), purged=s.purged | {n},
                      edges=frozenset(e for e in s.edges if n not in (e[0], e[2])),
                      copies=frozenset(c for c in s.copies if c[0] != n),
                      rows=s.rows + (Row("purge", n, x.revision + 1, None, NO_LINK, clock),), clock=clock)


def serve(s, m):
    """The server after request M, and its answer."""
    if m.kind == "mark":
        return s, ("ok",)           # the sync's own read: its answer shows the database's mark now
    if m.kind == "page":
        return s, serve_page(s, m.key[0])
    if m.kind == "get":
        x = node_of(s, m.key[0])
        return s, (("ok", head(s, m.key[0]), x.content) if x else ("404",))
    if m.kind == "links":
        if not node_of(s, m.key[0]):
            return s, ("404",)
        return s, ("ok", frozenset(e for e in s.edges if e[0] == m.key[0]))
    if m.kind == "lookup":
        hit = next((r for r in s.ids if r[0] == m.key[0]), None)
        return s, (("found", hit[2]) if hit else ("unknown",))
    if m.kind == "copy":
        hit = next((c for c in s.copies if c[:2] == m.key), None)
        return s, (("ok", hit[2]) if hit else ("404",))
    if m.kind == "put":
        request, expected, content, tags, mark = m.key
        hit = next((r for r in s.ids if r[0] == request), None)
        if hit:
            return s, ("replay", hit[2], head(s, "a") if node_of(s, "a") else None)
        if s.shows and mark is not None and mark != s.mark:
            return s, ("restored",)     # judged after the request ID, before the node: nothing written
        x = node_of(s, "a")
        if x is None:
            return s, ("404",)
        if x.revision != expected:
            return s, ("412",)
        s = bump(s, "a", "update", content, tags, None, request)
        return s, ("200", head(s, "a"), (content, tags))
    raise AssertionError(m.kind)


# ---- the world


class Local(NamedTuple):
    """Node a's outgoing machine, cut down: the agreed base, the latest
    save (body, tags, place), at most one frozen request (its ID, If-Match
    and what it sent), the IDs a purge left kept, a 412 that left the base
    behind, and an end: "" while live, "review" or "dead". Settle's reads
    are durable: a crash keeps them."""
    base: object
    save: tuple
    frozen: object = None
    expected: int = 0
    sent: tuple = ()      # (body, tags, the base's place it was sent from, the mark its copies carry)
    kept: tuple = ()      # ((request, sent, expected),) kept on a Dead node
    stale: bool = False
    end: str = ""
    reason: str = ""
    found: tuple = ()     # settle's lookups: ((request, (revision or None, head when asked)),)
    copy: object = None   # settle's copy read: (content, tags), or "404"
    made: int = 0         # request IDs made so far


class Left(NamedTuple):
    peers: int = 0
    places: int = 0       # peer archives or moves: a revision with the content kept
    edits: int = 0
    drops: int = 0
    crashes: int = 0
    backups: int = 0
    restores: int = 0
    swaps: int = 0
    upgrades: int = 0
    purges: int = 0
    glitches: int = 0


class Ghost(NamedTuple):
    known: int = 0        # server.breaks when the client last started again
    blind: int = 0        # writes of ours that landed on a version the client never saw
    harm: int = 0         # of those, ones over a version unlike the base it was sent from
    proved: int = 0       # rollbacks the client proved without a 410
    marked: int = 0       # restores an answer's mark showed the client (M1r2)
    swapped: bool = False # the file was swapped in by hand: it kept its mark (the guide's "not covered")


class World(NamedTuple):
    server: Server
    backup: object
    client: object
    local: Local
    session: int
    waiting: frozenset
    wire: tuple
    left: Left
    ghost: Ghost
    strips: str | None = None   # a proxy strips Techo-Mark: from the sync's read ("sync"), or from all ("all")


class Msg(NamedTuple):
    kind: str             # page, get, links, put, lookup, copy; an answer ends in "!"
    session: int
    epoch: int
    key: tuple
    body: tuple = ()      # an answer; on a PUT, the ghost of the base it was sent from
    mark: object = None   # on an answer, the database's restore mark it shows; None: none shown


def ordered(messages):
    return tuple(sorted(messages, key=repr))


def content(base):
    return (base.body, base.tags, base.place)


def wkey(kind, key):
    """What the client waits on: one page, one write, one read a node."""
    return (kind,) if kind in ("page", "put") else (kind, key[0])


def send(w, kind, key, body=()):
    m = Msg(kind, w.session, w.client.epoch, key, body)
    return w._replace(wire=ordered(w.wire + (m,)), waiting=w.waiting | {wkey(kind, key)})


# ---- the client


def start_again(w, mark=None):
    """A 410, a rollback the client proved, or an answer showing another
    restore MARK: the core's rebuild. A live or dead node a is settled; a
    review is a record that re-checks itself."""
    bases = {"a"} if w.local.end in ("", "dead") else set()
    return w._replace(client=F["rebuild"](w.client, bases, mark),
                      local=w.local._replace(found=(), copy=None, stale=False),
                      ghost=w.ghost._replace(known=w.server.breaks))


def take_events(w, events):
    for event in events:
        if event[0] == "rollback":
            assert w.server.breaks > w.ghost.known, "a rollback proved where none happened"
            w = start_again(w)
            return w._replace(ghost=w.ghost._replace(proved=w.ghost.proved + 1))
        if event[0] == "purged" and event[1] == "a" and w.local.end == "":
            w = w._replace(local=dead(w.local))
        if event[0] == "landed" and event[2] == "a":
            w = landed(w, event[1], event[3], event[4])
    return w


def dead(l):
    """Dead: nothing is sent; the frozen request's ID is kept, not retired
    (a restore can bring the node back with our write in it)."""
    kept = l.kept + (((l.frozen, l.sent, l.expected),) if l.frozen else ())
    return l._replace(end="dead", frozen=None, kept=kept, stale=False)


def sent_of(l, request):
    if request == l.frozen:
        return l.sent
    return next(k[1] for k in l.kept if k[0] == request)


def ours(l, request, revision, node, mark):
    """A request of ours landed at REVISION: it is the base, its body as
    sent. Its `updated`, stored tags and place (a write keeps the node's
    place) come from the node shown when that is at REVISION; else (0c reads
    the copy) the tags and place it was sent with, `updated` unknown. MARK:
    the mark of the answer that showed it."""
    sent = sent_of(l, request)
    if node is not None and node.revision == revision:
        updated, tags, place = node.updated, node.meta[0], node.meta[1]
    else:
        updated, tags, place = 0, sent[1], sent[2]
    base = Base(revision, updated, revision, sent[0], tags, place, request, mark)
    kept = tuple(k for k in l.kept if k[0] != request)
    if l.frozen and l.frozen != request:
        kept += ((l.frozen, l.sent, l.expected),)      # given up: the base moved on
    # A place the save never changed follows the server's (0c hands a place
    # change to the queue's rebase, which takes the head's).
    save = l.save[:2] + ((place,) if l.save[2] == l.base.place else l.save[2:])
    return l._replace(base=base, save=save, frozen=None, kept=kept, stale=False)


def landed(w, request, revision, node):
    """A page carried a request of ours: as a replay, true whenever it comes."""
    l = w.local
    if l.end or (request != l.frozen and request not in {k[0] for k in l.kept}):
        return w
    if node is None:
        return w._replace(local=dead(l))
    return w._replace(local=ours(l, request, revision, node, w.client.mark))


def visible(before, after, observed):
    """The fingerprint rule, held to the ghost: in one epoch, after the
    client takes an answer showing a node at revision r with `updated` u,
    it never still holds a head of that node at r with another `updated`."""
    if after.epoch != before.epoch:
        return
    tombs = dict(before.tombs)
    for node in observed:
        if node is None or node.id in tombs:
            continue
        held = F["head_of"](after, node.id)
        assert not (held and held.revision == node.revision and held.updated != node.updated), \
            f"one revision with two updated, held after an answer showed it: {held} {node}"


def deliver(w, m):
    """The client takes answer M. Its restore mark first (rules 3 and 4): one
    synced away from settles nothing; another, or the first, settles nothing
    either: a sync is due, and its own read (kind "mark") decides: the mark
    synced to, the other was late; another, a restore: the client starts
    again under it."""
    kind = m.kind[:-1]
    if m.session == w.session:
        w = w._replace(waiting=w.waiting - {wkey(kind, m.key)})
    if kind == "mark":
        if m.session != w.session:
            return w
        c2, verdict = F["synced_read"](w.client, m.mark)
        if verdict in ("first", "restored"):
            w = start_again(w._replace(client=c2), m.mark)
            marked = w.ghost.marked + (verdict == "restored")
            return w._replace(ghost=w.ghost._replace(marked=marked))
        return w._replace(client=c2)
    c2, verdict = F["seen_mark"](w.client, m.mark)
    if verdict in ("drop", "sync"):
        return w._replace(client=c2)
    w = w._replace(client=c2)
    c, l = w.client, w.local
    if kind == "put":
        return put_answer(w, m)
    if m.session != w.session or m.epoch != c.epoch:
        return w
    if kind == "page":
        if m.body[0] == "410":
            return start_again(w)
        c2, events = F["accept_page"](c, m.epoch, m.key[0], m.body[1], m.key[1])
        if m.key[0] == c.cursor and ("rollback",) not in events:
            visible(c, c2, [i.node for i in m.body[1].items])
        return take_events(w._replace(client=c2), events)
    if kind == "get":
        if m.body[0] == "404":
            return w._replace(client=F["node_gone"](c, m.epoch, m.key[0]))
        c2, events = F["accept_node"](c, m.epoch, m.body[1], m.body[2], m.key[1])
        if ("rollback",) not in events:
            visible(c, c2, [m.body[1]])
        return take_events(w._replace(client=c2), events)
    if kind == "links":
        if m.body[0] == "404":
            return w._replace(client=F["node_gone"](c, m.epoch, m.key[0]))
        c2 = F["accept_links"](c, m.epoch, m.key[0], m.key[1], m.body[1])
        source, fence = m.key[0], m.key[1]
        if dict(c.links).get(source, -1) == fence and source not in dict(c.tombs):
            # The fence is per source: the answer to the current read is taken,
            # whatever pages came meanwhile (T2).
            assert source not in dict(c2.links), "a links answer to the current read was not taken"
        return w._replace(client=c2)
    if "a" not in c.settle:
        return w
    if kind == "lookup":
        hit = m.body[1] if m.body[0] == "found" else None
        found = tuple(f for f in l.found if f[0] != m.key[0]) + ((m.key[0], (hit, m.key[1])),)
        return w._replace(local=l._replace(found=found))
    if kind == "copy":
        return w._replace(local=l._replace(copy=m.body[1] if m.body[0] == "ok" else "404"))
    raise AssertionError(kind)


def put_answer(w, m):
    """Our write's answer. An applied one is true whenever it comes (the
    guide, "What you may rely on", 2); a refusal counts only for the live
    copy of the frozen request, in this epoch."""
    c, l = w.client, w.local
    request = m.key[0]
    if request != l.frozen or l.end:
        return w
    status = m.body[0]
    if status == "200":
        node = m.body[1]
        c2, events = F["answered"](c, m.epoch, request, node.revision, node.updated)
        c2, more = F["accept_node"](c2, m.epoch, node, m.body[2][0])
        if m.epoch == c.epoch and ("rollback",) not in events + more:
            visible(c, c2, [node])
        return take_events(w._replace(client=c2, local=ours(l, request, node.revision, node, m.mark)),
                           events + more)
    if status == "replay":
        revision, node = m.body[1], m.body[2]
        if node is None:
            return w._replace(local=dead(l))
        c, events = F["answered"](c, m.epoch, request, revision,
                                  node.updated if node.revision == revision else 0)
        return take_events(w._replace(client=c, local=ours(l, request, revision, node, m.mark)), events)
    if status == "restored":
        if m.epoch == c.epoch and m.session == w.session and m.mark is None:
            # Its mark stripped by a proxy: to a write that carried the mark synced to, a sign of a restore
            # with no mark to read: a sync is due, and its read decides (round 3, S3-3).
            c2, _ = F["stripped_restored"](c, m.key[4])
            return w._replace(client=c2)
        return w    # a copy sent with the mark synced away from: settled by the restore's own settle
    if m.epoch != c.epoch or m.session != w.session:
        return w
    if status == "412":
        # Final with the echo: never lands. Read the head, then Decide.
        return w._replace(client=F["forget"](c, request), local=l._replace(frozen=None, stale=True))
    if status == "404":
        # Our write's own echoed 404 (0c's L2): the node is gone.
        return w._replace(local=dead(l))
    raise AssertionError(status)


def settle_decision(w):
    """What settle says for node a now, or None while its read is not in."""
    c, l = w.client, w.local
    if "a" not in c.settle:
        return None
    tomb = F["tomb_of"](c, "a")
    h, b = F["head_of"](c, "a"), F["body_of"](c, "a")
    if tomb == "feed" or (c.caught_up and h is None and tomb is None):
        node = current = None
    elif h is None or b is None or "a" in F["body_needed"](c) or tomb == "read":
        return None
    else:
        node, current = h, (b.text, h.meta[0], h.meta[1])
    marks = ((l.frozen, l.sent[3]),) if l.frozen else ()
    held = F["held_back"](c, marks + tuple((k[0], k[1][3]) for k in l.kept))
    return F["settle"](l.base, node, current, dict(l.found), l.copy, l.save, l.frozen,
                       tuple(k[0] for k in l.kept), held)


def decide(l, h, b, mark):
    """0c's Decide, cut down to three fields: a three-way merge of the base,
    the latest save and the head; a field changed on both sides, unequal,
    reviews (body-contract.md's prose merge is not modelled). The head, read
    under MARK, becomes the base."""
    merged = []
    for mine, base, theirs in zip(l.save, content(l.base), (b.text, h.meta[0], h.meta[1])):
        if mine == base or mine == theirs:
            merged.append(theirs)
        elif theirs == base:
            merged.append(mine)
        else:
            return l._replace(end="review", reason="prose", stale=False)
    return l._replace(base=Base(h.revision, h.updated, h.snapshot, b.text, h.meta[0], h.meta[1], mark=mark),
                      save=tuple(merged), stale=False)


def apply_settle(w, decision):
    c, l = w.client, w.local
    c = F["settled"](c, "a")
    l = l._replace(found=(), copy=None, end="" if l.end == "dead" else l.end)
    if decision == "dead":
        return w._replace(client=c, local=dead(l))
    if decision == "confirmed":
        # The base stands, read again in this epoch: under its mark from now on (rule 1). A frozen
        # request held back goes again unchanged, its ID, with that mark (rule 5).
        return w._replace(client=c, local=l._replace(base=replace(l.base, mark=c.mark)))
    if decision == "review":
        return w._replace(client=c, local=l._replace(end="review", reason="restored"))
    h, b = F["head_of"](c, "a"), F["body_of"](c, "a")
    if decision[0] == "landed":
        _, request, revision = decision
        c, _ = F["answered"](c, c.epoch, request, revision, h.updated if h.revision == revision else 0)
        return w._replace(client=c, local=ours(l, request, revision, h, c.mark))
    if l.frozen:
        # It never lands in this lineage (settle's rule 9): retired.
        c = F["forget"](c, l.frozen)
        l = l._replace(frozen=None)
    for request, _, expected in l.kept:
        if h.revision > expected:      # asked after a read past its If-Match: never lands here
            c = F["forget"](c, request)
    held = F["held_back"](c, tuple((k[0], k[1][3]) for k in l.kept))
    for request in held:
        c = F["forget"](c, request)    # its lookup said unknown_request, final: every copy carried a mark
    l = l._replace(kept=tuple(k for k in l.kept if h.revision <= k[2] and k[0] not in held))
    if decision == "adopt":
        base = Base(h.revision, h.updated, h.snapshot, b.text, h.meta[0], h.meta[1], mark=c.mark)
        return w._replace(client=c, local=l._replace(base=base, save=(b.text, h.meta[0], h.meta[1])))
    assert decision == "merge", decision
    return w._replace(client=c, local=decide(l, h, b, c.mark))


def apply_ready(w):
    """Incoming apply of a's newer head, through 0c's Decide, or None."""
    c, l = w.client, w.local
    if l.end or l.frozen or not F["appliable"](c, "a"):
        return None
    h, b = F["head_of"](c, "a"), F["body_of"](c, "a")
    if h.revision <= l.base.revision:
        return None
    return decide(l, h, b, c.mark)


def put_ghost(w):
    """What the oracle needs of a PUT: the base it was sent from, and what
    the client knew of restores then."""
    b = w.local.base
    return (b.revision, b.updated, content(b), w.ghost.known, w.server.breaks)


def client_moves(w, quiet=False):
    c, l = w.client, w.local
    room = len(w.wire) < WIRE
    decision = settle_decision(w)
    if decision is not None:
        if isinstance(decision, tuple) and decision[0] in ("lookup", "copy"):
            kind = decision[0]
            asked = F["head_of"](c, "a").revision
            key = (decision[1], asked) if kind == "lookup" else ("a", decision[1])
            if room and wkey(kind, key) not in w.waiting:
                yield kind, send(w, kind, key)
        else:
            yield f"settle {decision[0] if isinstance(decision, tuple) else decision}", apply_settle(w, decision)
    applied = apply_ready(w)
    if applied is not None:
        yield "apply", w._replace(local=applied)
    if c.suspect is not None:
        # A sync is due: its own read first. Anything else would be set aside until its read decides. Its
        # reads go within a budget; then the sync stalls, for the person to see and resume (round 3, S2-C).
        if c.sync_stalled:
            yield "resume sync", w._replace(client=F["sync_resumed"](c))
        elif room and wkey("mark", ("mark",)) not in w.waiting:
            c2, go = F["sync_sent"](c)
            yield "sync", send(w._replace(client=c2), "mark", ("mark",)) if go else w._replace(client=c2)
        return
    if not room or "a" in c.settle:
        live = False
    else:
        live = not l.end and not l.stale and ("put",) not in w.waiting and not F["tomb_of"](c, "a")
    if live and l.frozen:
        # Rule 2: a revision goes with the mark of the answer it was read in.
        yield "resend", send(w, "put", (l.frozen, l.expected) + l.sent[:2] + (l.base.mark,), put_ghost(w))
    elif live and l.save != content(l.base):
        request = f"r{l.made + 1}"
        sent = (l.save[0], l.save[1], l.base.place, l.base.mark)
        w2 = w._replace(client=F["freeze"](c, request, "a"),
                        local=l._replace(frozen=request, expected=l.base.revision, sent=sent, made=l.made + 1))
        yield "put", send(w2, "put", (request, l.base.revision) + sent[:2] + (l.base.mark,), put_ghost(w))
    if room:
        needed = F["body_needed"](c) | ({"a"} if l.stale and not F["tomb_of"](c, "a") else set())
        for n in sorted(needed):
            if ("get", n) not in w.waiting:
                held = F["head_of"](c, n)
                # After a 412 to If-Match e, the server held a revision above e.
                floor = max(held.revision if held else 0, l.base.revision + 1 if n == "a" and l.stale else 0)
                yield f"read {n}", send(w, "get", (n, floor))
        for s in sorted(F["links_needed"](c)):
            if ("links", s) not in w.waiting:
                c2 = F["links_sent"](c, s)
                yield f"links {s}", send(w._replace(client=c2), "links", (s, dict(c2.links)[s]))
        if ("page",) not in w.waiting and (not quiet or stale(w)):
            yield "poll", send(w, "page", (c.cursor, F["provisional"](c)))


def stale(w):
    """The quiet scheduler's timer: a poll would teach the client something,
    or a landing of ours waits for a page to carry it."""
    c, s = w.client, w.server
    return (not c.caught_up or F["provisional"](c) or c.seq != len(s.rows)
            or (c.cursor is not None and verdict(s, c.cursor) is None))


def timeouts(w):
    for key in sorted(w.waiting, key=repr):
        if not any(m.session == w.session and wkey(m.kind.rstrip("!"), m.key) == key for m in w.wire):
            yield f"timeout {key[0]}", w._replace(waiting=w.waiting - {key})


# ---- the world's moves


def serves(w):
    for m in dict.fromkeys(w.wire):
        if m.kind.endswith("!"):
            continue
        s, answer = serve(w.server, m)
        w2 = blind_check(w, m, s) if m.kind == "put" and s is not w.server else w._replace(server=s)
        wire = list(w2.wire)
        wire.remove(m)
        shown = s.mark if s.shows else None   # every answer about the nodes shows it (the guide, "On answers")
        if w.strips == "all" or w.strips == "sync" and m.kind == "mark":
            shown = None                      # a proxy strips it (not covered: round 3, S2-C and S3-3)
        yield f"serve {m.kind}", w2._replace(wire=ordered(wire + [Msg(m.kind + "!", m.session, m.epoch,
                                                                      m.key, answer, shown)]))
        if m.kind == "get" and w.left.glitches and answer[0] == "ok":
            wire = list(w.wire)
            wire.remove(m)
            yield "serve get, a proxy's 404", w._replace(
                wire=ordered(wire + [Msg("get!", m.session, m.epoch, m.key, ("404",))]),
                left=w.left._replace(glitches=w.left.glitches - 1))


def blind_check(w, m, s):
    """Our write landed: did its If-Match name the version the client sent
    it from? Judged by the base at send: its `updated` when known, else its
    content. A write sent while the client knew of every restore, with none
    while it was out, must never land on a version it did not see."""
    expected, (base_revision, base_updated, base_content, known, breaks) = m.key[1], m.body
    there = next(v for v in w.server.history if v[:2] == ("a", expected))
    seen = there[2] == base_updated or there[3:6] == base_content
    if seen:
        return w._replace(server=s)
    assert not (known == breaks == w.server.breaks), \
        "a write sent with every restore known, none in flight, landed on a version it never saw"
    # M1r2: a write that carried the mark, to a server that checks it, never lands blind; but a file
    # swapped in by hand keeps its mark (the guide, "What it does not cover").
    assert m.key[4] is None or not w.server.shows or w.ghost.swapped, \
        "a write of ours that carried the mark landed on a version it never saw"
    harm = there[3:6] != base_content
    return w._replace(server=s, ghost=w.ghost._replace(blind=w.ghost.blind + 1, harm=w.ghost.harm + harm))


def deliveries(w):
    for m in dict.fromkeys(w.wire):
        if m.kind.endswith("!"):
            wire = list(w.wire)
            wire.remove(m)
            yield f"deliver {m.kind}", deliver(w._replace(wire=tuple(wire)), m)


def peer_moves(w):
    s, left = w.server, w.left
    if left.peers:
        spend = left._replace(peers=left.peers - 1)
        for n in NODES:
            if node_of(s, n):
                yield f"peer writes {n}", w._replace(server=bump(s, n, "update", f"P{s.clock + 1}"), left=spend)
                yield f"peer tags {n}", w._replace(server=bump(s, n, "tags", None, f"T{s.clock + 1}"), left=spend)
        if node_of(s, "a") and node_of(s, "b"):
            op = "unlink" if EDGE in s.edges else "link"
            yield f"peer {op}s", w._replace(server=link_row(s, op), left=spend)
    if left.places and node_of(s, "a"):
        spend = left._replace(places=left.places - 1)
        state, parent = node_of(s, "a").place
        archived = ("archived" if state == "active" else "active", parent)
        moved = (state, "P" if parent == "top" else "top")
        yield "peer archives a", w._replace(server=bump(s, "a", "archive", place=archived), left=spend)
        yield "peer moves a", w._replace(server=bump(s, "a", "move", place=moved), left=spend)
    if left.purges:
        for n in NODES:
            if node_of(s, n):
                yield f"peer purges {n}", w._replace(server=purge(s, n), left=left._replace(purges=left.purges - 1))
    if left.backups and w.backup is None:
        yield "backup", w._replace(backup=s, left=left._replace(backups=left.backups - 1))
    if w.backup is not None and (left.restores or left.swaps):
        old = w.backup
        same = ("clock", "breaks", "mark", "ever")
        changed = old._replace(**{k: 0 for k in same}) != s._replace(**{k: 0 for k in same})
        back = old._replace(clock=s.clock, breaks=s.breaks + changed, ever=s.ever)
        if left.restores:
            yield "restore", w._replace(server=back._replace(mark=s.mark + 1),
                                        left=left._replace(restores=left.restores - 1))
        if left.swaps:
            # The ghost notes only a swap that changed what the server held: one that changed nothing
            # can make no write land blind, and `breaks` already tells those apart.
            yield "swap", w._replace(server=back._replace(mark=s.mark), left=left._replace(swaps=left.swaps - 1),
                                     ghost=w.ghost._replace(swapped=w.ghost.swapped or changed))
    if left.upgrades:
        yield "upgrade", w._replace(server=s._replace(fmt=s.fmt + 1), left=left._replace(upgrades=left.upgrades - 1))


def fault_moves(w):
    left = w.left
    if left.drops:
        for m in dict.fromkeys(w.wire):
            wire = list(w.wire)
            wire.remove(m)
            yield f"drop {m.kind}", w._replace(wire=tuple(wire), left=left._replace(drops=left.drops - 1))
    if left.crashes:
        yield "crash", w._replace(session=w.session + 1, waiting=frozenset(),
                                  left=left._replace(crashes=left.crashes - 1))
    if left.edits and not w.local.end and w.local.save[0] != "L":
        yield "edit", w._replace(local=w.local._replace(save=("L",) + w.local.save[1:]),
                                 left=left._replace(edits=left.edits - 1))


def moves(w):
    yield from serves(w)
    yield from deliveries(w)
    yield from client_moves(w)
    yield from timeouts(w)
    yield from peer_moves(w)
    yield from fault_moves(w)


# ---- checks


def strict(w):
    """The client has started again since the server's last break."""
    return w.ghost.known == w.server.breaks


def check(before, label, w):
    c, l, s = w.client, w.local, w.server
    if label.startswith("deliver ") and label != "deliver mark!" and before.client.suspect is not None:
        # Rule 3: while a sync is due the client does not know which database is serving: no answer but the
        # sync's own read settles anything, whatever mark it shows.
        assert (c, l) == (before.client, before.local), f"{label}: an answer settled something while a sync was due"
    if label == "deliver put!" and l.base != before.local.base and s.shows \
            and not w.ghost.swapped and s.mark != 0 \
            and (before.client.suspect is not None or before.client.mark == s.mark):
        # S1-A (the M1r2 review, round 3): once the client has a sign of the restore, a write of ours called
        # landed is one the database now serving holds.
        assert any(v[:3] == ("a", l.base.revision, l.base.updated) and v[6] is not None for v in s.history), \
            f"{label}: after a sign of the restore, a write of ours called landed the database now serving lacks"
    feed = {n for n, how in c.tombs if how == "feed"}
    assert not feed & {h.id for h in c.heads}, f"{label}: a purged node's head is held"
    assert not feed & {b.id for b in c.bodies}, f"{label}: a purged node's body is held"
    assert not any(e[0] in feed or e[2] in feed for e in c.edges), f"{label}: an edge of a purged node"
    assert c.cursor is None or isinstance(c.cursor, str), f"{label}: the cursor is not the server's text"
    if label in ("put", "resend"):
        assert "a" not in c.settle and not l.end and not l.stale, f"{label}: a write while settling or ended"
        assert l.expected == l.base.revision, f"{label}: If-Match is not the base's revision"
    # Saves survive: a field of the save changes only by an edit, or where
    # the save held the base's value (nothing of ours in it).
    if l.save != before.local.save and label != "edit":
        old = before.local
        for new, mine, base in zip(l.save, old.save, content(old.base)):
            assert new == mine or mine == base, f"{label}: a local save was overwritten"
    if strict(w):
        history = {(h[0], h[1]): h for h in s.history}
        for h in c.heads:
            v = history.get((h.id, h.revision))
            assert v is not None and v[2] == h.updated and (v[4], v[5]) == h.meta, \
                f"{label}: a head that is no version of the server's: {h}"
        for b in c.bodies:
            v = history.get((b.id, b.answer))
            assert v is not None and v[3] == b.text, f"{label}: a body that is no version of the server's"
        for h in c.heads:
            if F["appliable"](c, h.id):
                assert history[(h.id, h.revision)][3] == F["body_of"](c, h.id).text, \
                    f"{label}: a target of two versions (T1)"


def agrees(w):
    """At a drained end: the cache is the server's, node for node."""
    c, s = w.client, w.server
    living = dict(s.nodes)
    if {h.id for h in c.heads} != set(living) or c.edges != s.edges:
        return False
    for h in c.heads:
        x = living[h.id]
        if (h.revision, h.updated, h.meta) != (x.revision, x.updated, (x.tags, x.place)):
            return False
        if F["body_of"](c, h.id).text != x.content:
            return False
    return True


def lost_reads(w):
    """Versions a lost lineage held, made by a peer: what only a node read
    served before the hand swap can have shown the client."""
    s = w.server
    return {v[:3] for v in s.ever - s.history if v[6] is None}


def guide_limit(w):
    """The guide's limit, exactly: every difference between the cache (and
    a clean node's base) and the server is a version a lost lineage held,
    made by a peer, that only a node read served before the swap shows."""
    c, l, s = w.client, w.local, w.server
    living, lost = dict(s.nodes), lost_reads(w)
    if {h.id for h in c.heads} != set(living) or c.edges != s.edges:
        return False
    for h in c.heads:
        x = living[h.id]
        if (h.revision, h.updated, h.meta) != (x.revision, x.updated, (x.tags, x.place)) \
                and (h.id, h.revision, h.updated) not in lost:
            return False
    x = living.get("a")
    if l.end == "" and x and (l.base.revision, l.base.updated) != (x.revision, x.updated):
        return ("a", l.base.revision, l.base.updated) in lost
    return True


def ours_landed(s):
    """(body, tags) of every version of a in this lineage a request of ours made."""
    return {(v[3], v[4]) for v in s.history if v[0] == "a" and v[6] is not None}


def check_end(w, counts, swapped=True):
    c, l, s = w.client, w.local, w.server
    assert not w.wire and not w.waiting, "drain: messages left"
    if c.sync_stalled:
        # The sync stalled where no read shows a mark (a proxy strips it): the end the person sees, nothing
        # settled meanwhile (round 3, S2-C and S3-3).
        assert w.strips, "drain: the sync stalled with a mark to read"
        counts["the sync stalled: no mark to read through the proxy"] += 1
        return
    assert F["drained"](c), f"drain: an obligation is left: {c}"
    if strict(w):
        assert agrees(w), "drain: the cache is not the server's"
    else:
        # Only a hand swap the cursor never caught leaves the client unaware.
        assert swapped, "drain: a restore the client never started again after, with no hand swap"
        if agrees(w):
            counts["a swapped file unnoticed, the cache still the server's"] += 1
        else:
            assert guide_limit(w), "drain: a difference no read served before the swap explains"
            counts["the guide's limit: a node read served before the swap, never noticed"] += 1
    if w.ghost.harm:
        counts["a write of ours landed over another's version, never learned"] += 1
    if l.end == "":
        assert not l.frozen and not l.stale and l.save == content(l.base), "drain: a live node with work left"
        if strict(w):
            x = node_of(s, "a")
            assert x and (l.base.revision, content(l.base)) == (x.revision, (x.content, x.tags, x.place)), \
                "drain: a clean node the server disagrees with"
        counts["clean"] += 1
    elif l.end == "dead":
        assert not node_of(s, "a") or not strict(w), "drain: dead, but the server has the node"
        counts["dead"] += 1
    elif l.reason == "restored":
        needless = any(h[:3] == ("a", l.base.revision, l.base.updated) for h in s.history)
        counts["review restored" + (" NEEDLESS: the base is in this lineage" if needless else "")] += 1
    else:
        # A conflict review is never over a write of ours this lineage holds:
        # that would merge our own write as a peer's change.
        assert l.save[:2] not in ours_landed(s), "drain: our own landed write reviewed as a peer's change"
        counts[f"review {l.reason}"] += 1


QUIET = Left()


def quiet_step(w):
    """The quiet scheduler's next step: serve, deliver, then the client's
    own work, then a timeout. None at a fixpoint."""
    for label, v in serves(w):
        if "proxy" not in label:
            return label, v
    for step in deliveries(w):
        return step
    # The mark cannot be read through this proxy: the sync stalls, for the person to see (S2-C).
    if not (w.client.sync_stalled and w.strips):
        for step in client_moves(w, quiet=True):
            return step
    for step in timeouts(w):
        return step
    return None


def drain(w, memo, limit=160):
    path = []
    w = w._replace(left=QUIET)
    for _ in range(limit):
        if w in memo:
            end = memo[w]
            break
        path.append(w)
        step = quiet_step(w)
        if step is None:
            end = w
            break
        label, v = step
        check(w, label, v)
        w = v
    else:
        raise AssertionError("drain: no fixpoint within the step limit")
    for v in path:
        memo[v] = end
    return end


def explore(start, depth, swapped=True):
    seen, frontier, transitions = {start}, [start], 0
    for _ in range(depth):
        nxt = []
        for w in frontier:
            for label, v in moves(w):
                check(w, label, v)
                transitions += 1
                if v not in seen:
                    seen.add(v)
                    nxt.append(v)
        frontier = nxt
    memo, ends, counts = {}, set(), Counter()
    blind = proved = marked = 0
    for w in seen:
        end = drain(w, memo)
        blind, proved = max(blind, end.ghost.blind), max(proved, end.ghost.proved)
        marked = max(marked, end.ghost.marked)
        if end not in ends:
            ends.add(end)
            check_end(end, counts, swapped)
    return len(seen), transitions, counts, (blind, proved, marked)


def world(left, synced=True, shows=True, held=True):
    """Two nodes at revision 1 and the edge a -> b, made before the feed.
    SYNCED: the client holds them, caught up, with a's base; else it starts
    empty and replays from the beginning. SHOWS: the server shows the restore
    mark and checks a write's (M1r2); the client then holds the mark its
    base was read with, unless not HELD: an install from before the mark,
    whose base has none and is read again before it is written (rule 1);
    else neither has one."""
    a, b = SNode(1, 1, 1, "A", "t", HOME), SNode(1, 2, 1, "B", "t", HOME)
    rows = (Row("create", "a", 1, None, NO_LINK, 1), Row("create", "b", 1, None, NO_LINK, 2),
            Row("link", "a", 1, None, None, 3))
    versions = frozenset({("a", 1, 1, "A", "t", HOME, None), ("b", 1, 2, "B", "t", HOME, None)})
    s = Server((("a", a), ("b", b)), frozenset(), frozenset({EDGE}), rows,
               frozenset({("a", 1, ("A", "t")), ("b", 1, ("B", "t"))}), (), versions, versions, 0, 0, 3, 0, shows)
    mark = 0 if shows and held else None
    if synced:
        c = Client(cursor=cursor(s, 3), seq=3, caught_up=True,
                   heads=(Head("a", 1, 1, 1, ("t", HOME)), Head("b", 1, 2, 1, ("t", HOME))),
                   bodies=(Body("a", 1, "A"), Body("b", 1, "B")), edges=frozenset({EDGE}), mark=mark)
    else:
        c = Client(mark=mark)   # empty, the mark held from an earlier session; none if not HELD
    if synced and not held:
        c = replace(c, settle=frozenset({"a"}))   # rule 1: a base held from before the mark is read again
    return World(s, None, c, Local(Base(1, 1, 1, "A", "t", HOME, mark=mark), ("A", "t", HOME)), 0, frozenset(), (),
                 left, Ghost())


class Expect(NamedTuple):
    restored: bool = False    # a review "restored" may end it
    proof: bool = False       # its history must make the client prove a rollback
    never_dead: bool = False  # node a never ends dead
    swapped: bool = False     # a hand swap may leave an end the client never noticed
    marked: bool = False      # `techo restore` on a server that shows the mark: the mark must reveal it,
    #                           and no write of ours lands over another's version (M1r2)


# name, start, depth, what its ends must show
SEEDS = (
    ("One lineage: two peer acts, our edit, a loss, a crash",
     world(Left(peers=2, edits=1, drops=1, crashes=1)), 12, Expect()),
    ("A purge: a peer act, a purge, a proxy's 404, a loss",
     world(Left(peers=1, purges=1, glitches=1, drops=1)), 14, Expect()),
    ("A 412, then a proxy's 404 on the head read: a peer act, our edit",
     world(Left(peers=1, edits=1, glitches=1)), 14, Expect(never_dead=True)),
    ("Bootstrap by replay: a peer act, a purge, a loss, a crash",
     world(Left(peers=1, purges=1, drops=1, crashes=1), synced=False), 12, Expect()),
    ("Restore from a backup, the mark: a backup, two peer acts, our edit, a loss",
     world(Left(peers=2, edits=1, drops=1, backups=1, restores=1)), 12, Expect(True, marked=True)),
    ("Restore with archives and moves, the mark: a backup, two archives or moves, a peer act, our edit",
     world(Left(peers=1, places=2, edits=1, backups=1, restores=1)), 12, Expect(True, marked=True)),
    ("Restore and purge, the mark: a backup, a peer act, a purge, our edit",
     world(Left(peers=1, purges=1, edits=1, backups=1, restores=1)), 12, Expect(True, marked=True)),
    ("Restore with no mark held, the mark: an install from before it, a backup, two peer acts, our edit, a loss",
     world(Left(peers=2, edits=1, drops=1, backups=1, restores=1), held=False), 12, Expect(True, marked=True)),
    ("A proxy strips the mark from the sync's read, a restore: a backup, a peer act, our edit, a loss",
     world(Left(peers=1, edits=1, drops=1, backups=1, restores=1))._replace(strips="sync"), 11, Expect(True)),
    ("A proxy strips every mark after one was learnt, a restore: a backup, a peer act, our edit, a loss",
     world(Left(peers=1, edits=1, drops=1, backups=1, restores=1))._replace(strips="all"), 11, Expect(True)),
    ("Restore with archives and moves on a server that shows no mark, a 410: a backup, two archives or moves, "
     "a peer act, our edit",
     world(Left(peers=1, places=2, edits=1, backups=1, restores=1), shows=False), 12, Expect(True, True)),
    ("A file swapped in by hand, its mark kept: a backup, two peer acts, our edit",
     world(Left(peers=2, edits=1, backups=1, swaps=1)), 12, Expect(True, True, swapped=True)),
    ("A new cursor format, a 410: two peer acts, our edit, a loss, a crash",
     world(Left(peers=2, edits=1, drops=1, crashes=1, upgrades=1)), 11, Expect()),
)


def main():
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    for name, start, depth, expect in SEEDS:
        states, transitions, counts, (blind, proved, marked) = explore(start, depth, expect.swapped)
        assert not any("NEEDLESS" in k for k in counts), f"{name}: a needless review: {counts}"
        if not expect.restored:
            assert not any("restored" in k for k in counts), f"{name}: a review with nothing restored"
        if expect.proof:
            assert proved, f"{name}: its history must make the client prove a rollback, and none was"
        if expect.never_dead:
            assert not counts["dead"], f"{name}: node a ended dead"
        if expect.marked:
            assert marked, f"{name}: the restore mark must show the client the restore, and it never did"
            assert not counts["a write of ours landed over another's version, never learned"], \
                f"{name}: a write of ours landed over another's version where the mark was sent"
        shown = ", ".join(f"{n:,} {what}" for what, n in sorted(counts.items()))
        print(f"{name}: depth {depth}, {states:,} states, {transitions:,} transitions; "
              f"distinct drained ends: {shown}; rollbacks proved without a 410: "
              f"{'yes' if proved else 'none'}; restores the mark showed: {'yes' if marked else 'none'}; "
              f"writes of ours on a version never seen: "
              f"{'yes, sent before the client learned of a restore or out across one' if blind else 'none'}; "
              "all checks passed.")
    print(f"Bounds: 2 nodes, 1 edge, {LIMIT} items a page, at most {WIRE} messages on the wire, one page "
          "request out at a time; each state explored to the depth given, then drained to a fixpoint "
          "within 160 steps with every check.")


if __name__ == "__main__":
    main()
