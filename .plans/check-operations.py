"""Executable design model for the operation queue (slice 0d). Run with Python 3.10+.

Every outgoing step, in one queue per node: create, replace, move, Task
command, lifecycle, purge, move-children, link and unlink; and a bulk tag
rename as an account-wide entry. Dependencies across nodes are conditions on
another node's base, checked at dispatch. Each step that takes a request ID
is an instance of slice 0c's machine (note-upload.md, note-create.md): one ID
per frozen request, sent again the same after a fault and replayed by the
server; an echoed 412 is final; a refusal gives its ID up; no given-up ID
outlives a base advance; a late applied answer is taken. Two of the
person's events meet a Dead node (M3e0): a re-key makes a new node from its
latest save, as a create, and keep-local sends nothing; the Dead record
stays, with its request IDs. A save on a Dead node is taken and sends
nothing.

The server's guide, docs/api.md, is the only contract. Where this server
follows what the Techo build does and the guide does not say, a comment
says "this build", cites the source at the pin, and the client is shown
correct either way: Server.quirks makes this server behave the other way.

What 0c's own models explore is abstracted: the server here keeps the
request-ID contract, tags are stored as sent, and
a replace is never refused for its content. Reads and lookups are atomic,
served and answered in one event. Writes are messages: lost, sent again,
several copies in flight, a crash losing every answer on its way. The server
is this file's own; the Techo server's traces drive it in
check-request-traces.py. See operations.md.
"""

from collections import Counter, deque
from typing import NamedTuple

WIRE = 2          # a request is sent only while fewer messages than this are on the wire
BUDGET = 4        # sends of one frozen request between resumes (0c's attempt budget)
SYNC_BUDGET = BUDGET  # sync reads sent with no mark read before the sync stalls, for the person to resume
UNSHOWN = -1      # a sync due with no mark shown: a 412 restored a proxy stripped, to a copy with the mark synced to
CHILD_CAP = 1     # move-children moves at most this many a call (the server's 1,000)
TAG_CAP = 1       # a tag rename changes at most this many nodes a call (the server's 500)
DRAIN_BOUND = 80  # steps a drain may take

FOLDERS = ("project", "journal")
HOLDS = {"project": ("project", "journal", "note", "task", "contact"), "journal": ("note",),
         "note": (), "task": (), "contact": ()}
TASK = ("done", "wontdo", "reopen")
LIFE = ("archive", "unarchive", "trash", "untrash")
LIFE_TABLE = {("active", "archive"): "archived", ("archived", "unarchive"): "active",
              ("active", "trash"): "trashed", ("archived", "trash"): "trashed",
              ("trashed", "untrash"): "active"}
TASK_TABLE = {("TODO", "done"): "DONE", ("WONTDO", "done"): "DONE", ("TODO", "wontdo"): "WONTDO",
              ("DONE", "wontdo"): "WONTDO", ("DONE", "reopen"): "TODO", ("WONTDO", "reopen"): "TODO"}
TARGET = {"done": "DONE", "wontdo": "WONTDO", "reopen": "TODO", "archive": "archived",
          "unarchive": "active", "trash": "trashed", "untrash": "active", "purge": "purged"}
FIELD = dict([("move", "parent")] + [(op, "status") for op in TASK]
             + [(op, "state") for op in LIFE + ("purge",)])
COPIES = ("create", "replace") + TASK      # keep a copy at /revisions/{r}
ROW_OP = {"create": "create", "replace": "update"}
HELD = ("replace", "move", "children") + TASK + ("archive", "unarchive", "trash")   # never sent to a trashed base
PASSES = ("replace",) + TASK               # may pass a move waiting on its new parent (E)
APPLIED = (200, 201, 204)
OPEN = ("out", "read", "look", "stalled")  # the node's own request or recovery is under way
OWN_ENDS = ("refused", "review", "dead", "purged", "watch", "stopped")


def get(pairs, key, default=None):
    for k, v in pairs:
        if k == key:
            return v
    return default


def put(pairs, key, value):
    """A sorted tuple of pairs with KEY set to VALUE, or removed when VALUE is None."""
    out = tuple(kv for kv in pairs if kv[0] != key)
    if value is not None:
        out = tuple(sorted(out + ((key, value),), key=lambda kv: kv[0]))
    return out


# ------------------------------------------------------------------ the server


class Node(NamedTuple):
    kind: str
    rev: int
    state: str                 # active, archived or trashed; a purged node is in Server.purged
    parent: str | None = None
    text: str = ""             # prose and title, one token
    mentions: frozenset = frozenset()   # the id: links in the body
    tags: frozenset = frozenset()
    status: str | None = None  # a Task's


def content(n):
    return (n.text, n.mentions, n.tags)


class Server(NamedTuple):
    nodes: tuple = ()          # ((id, Node)): the live nodes
    purged: frozenset = frozenset()     # ids deleted: in use for ever
    copies: frozenset = frozenset()     # ((id, revision), Node): what a revision kept
    edges: frozenset = frozenset()      # (source, type, target)
    ids: tuple = ()            # ((request ID, (node, op, revision, type, target))): the change an ID made
    # Where the guide is silent the client must be correct whichever way a server behaves. A quirk makes
    # this server behave the other way: "loop-first" judges a move's loop before a trashed parent;
    # "no-trashed-children" refuses move-children on a trashed folder, 409 wrong_state; "link-state-first"
    # judges a trashed end before a missing target or a link already there; "task-kind-first" judges
    # not_a_task and wrong_status before wrong_state. None is the build's, which the traces hold.
    quirks: frozenset = frozenset()
    mark: int = 0              # the restore mark (M1r2)
    # Ghosts, for the checks: never read by the client.
    ours: tuple = ()           # (((id, revision), Node)): what each write of ours made
    edge_by: tuple = ()        # ((edge, maker)): who made each edge's last change, an ID or "peer"
    tag_by: tuple = ()         # ((id, maker)): whose write last set the node's tags
    text_by: tuple = ()        # ((id, maker)): whose write last set the node's body, its id: links included
    moved_by: tuple = ()       # ((id, revision)): what a move-children of ours made of each child


class Req(NamedTuple):
    rid: str | None            # Techo-Request-Id; None for move-children and a tag command
    node: str                  # a link's source; "*" for a tag command
    op: str
    pre: int | None            # If-Match; None for a create, a link and a tag command
    arg: object = None
    mark: int | None = None    # the copy's Techo-Mark (M1r2); None: none


class Ans(NamedTuple):
    rid: str | None
    node: str
    op: str
    status: int
    code: str | None = None
    replayed: bool = False
    rev: int | None = None     # the revision the write made, or a replay's item's
    now: Node | None = None    # the node after an applied write; a replay's node now, None once purged
    extra: tuple | None = None  # (moved, left) or (renamed, left)
    arg: object = None         # the request's, to name a link's edge, a target or a tag command
    echo: bool = True
    mark: int | None = 0       # the database's restore mark when it answered (M1r2); None: none shown


def live(s, n):
    return get(s.nodes, n)


def made(s, n):
    return live(s, n) is not None or n in s.purged


def ancestors(s, n):
    out, m = [], live(s, n)
    p = m.parent if m else None
    while p is not None and p not in out:
        out.append(p)
        m = live(s, p)
        p = m.parent if m else None
    return out


def verdict(s, parent, kind, keep_out):
    """A new parent's verdict. This build's order (nodes.sls:757-776 at the pin; the guide gives none):
    missing, trashed, loop, kind. Every verdict but ok is a 409, which the client takes alike."""
    if parent is None:
        return "ok"
    p = live(s, parent)
    if p is None:
        return "missing"
    loop = parent == keep_out or keep_out in ancestors(s, parent)
    if loop and "loop-first" in s.quirks:
        return "loop"
    if p.state == "trashed":
        return "trashed"
    if loop:
        return "loop"
    if (kind not in HOLDS[p.kind]) if kind else p.kind not in FOLDERS:
        return "wrong-kind"
    return "ok"


REFUSE = {"missing": "invalid_parent", "trashed": "invalid_parent", "loop": "would_loop",
          "wrong-kind": "invalid_parent"}


def write(s, n, node, copy=False, maker=None):
    s = s._replace(nodes=put(s.nodes, n, node))
    if copy:
        s = s._replace(copies=s.copies | {((n, node.rev), node)})
    if maker is not None:
        s = s._replace(tag_by=put(s.tag_by, n, maker))
    return s


def kids(s, n):
    return [i for i, m in s.nodes if m.parent == n]


def work(s, q, maker):
    """The route's work, no ID asked: (server, answer, the change row it made, or None). A write is judged
    404, then 412, then the state, then the route's own (the guide, "What can go wrong with a node"). Within
    a route the order is this build's (node-command, nodes.sls:879-905; task-command, tasks.sls:99-123;
    link-command, links.sls:149-164; all at the pin), which the guide does not promise."""
    n = live(s, q.node)

    def ans(status, code=None, **kw):
        return Ans(q.rid, q.node, q.op, status, code, arg=q.arg, echo=q.rid is not None, mark=s.mark,
                   **kw)

    if q.op == "create":
        kind, parent, body, status = q.arg
        if n is not None or q.node in s.purged:
            return s, ans(412, "precondition_failed"), None
        v = verdict(s, parent, kind, q.node)
        if v != "ok":
            return s, ans(409, REFUSE[v]), None
        node = Node(kind, 1, "active", parent, *body, status=status)
        s = s._replace(text_by=put(s.text_by, q.node, maker))
        return (write(s, q.node, node, copy=True, maker=maker), ans(201, rev=1, now=node),
                (q.node, "create", 1, None, None))
    if q.op in ("link", "unlink"):
        typ, target = q.arg
        edge = (q.node, typ, target)
        if n is not None and q.op == "link" and "link-state-first" in s.quirks and (
                n.state == "trashed" or (live(s, target) is not None and live(s, target).state == "trashed")):
            return s, ans(409, "wrong_state"), None
        if n is None or (q.op == "link" and live(s, target) is None):
            return s, ans(404, "not_found"), None
        there = edge in s.edges
        if q.op == "link" and there:
            # Kept: no change, so no ID kept (the guide, "What you may rely on", 4). That a link already
            # there is a 200 before either end's state is asked is this build's (links.sls:149-164).
            return s, ans(200), None
        if q.op == "unlink" and not there:
            return s, ans(404, "not_found"), None
        if q.op == "link" and "trashed" in (n.state, live(s, target).state):
            return s, ans(409, "wrong_state"), None
        s = s._replace(edges=(s.edges | {edge}) if q.op == "link" else (s.edges - {edge}),
                       edge_by=put(s.edge_by, edge, maker))
        return s, ans(201 if q.op == "link" else 204), (q.node, q.op, n.rev, typ, target)
    if q.op == "rename":
        old, new = q.arg
        carriers = [i for i, m in s.nodes if old in m.tags]
        for i in carriers[:TAG_CAP]:
            m = live(s, i)
            s = write(s, i, m._replace(rev=m.rev + 1, tags=(m.tags - {old}) | {new}), maker="rename")
        done = min(TAG_CAP, len(carriers))
        return s, ans(200, extra=(done, len(carriers) - done)), None
    if n is None:
        return s, ans(404, "not_found"), None
    if n.rev != q.pre:
        return s, ans(412, "precondition_failed"), None
    if q.op == "children":
        # This build runs move-children on a trashed folder (nodes.sls:642 at the pin); the guide says only
        # that children may be moved out of one. The client never sends it to a trashed folder.
        if n.state == "trashed" and "no-trashed-children" in s.quirks:
            return s, ans(409, "wrong_state"), None
        v = verdict(s, q.arg, None, q.node)
        if v != "ok":
            return s, ans(409, REFUSE[v]), None
        target = live(s, q.arg)
        movable = [i for i in kids(s, q.node) if live(s, i).state != "trashed"
                   and (target is None or live(s, i).kind in HOLDS[target.kind])][:CHILD_CAP]
        for i in movable:
            m = live(s, i)
            s = write(s, i, m._replace(rev=m.rev + 1, parent=q.arg))
            s = s._replace(moved_by=put(s.moved_by, i, m.rev + 1))
        return s, ans(200, extra=(len(movable), len(kids(s, q.node)))), None
    if q.op == "purge":
        if n.state != "trashed":
            return s, ans(409, "wrong_state"), None
        if kids(s, q.node):
            return s, ans(409, "has_children"), None
        s = s._replace(nodes=put(s.nodes, q.node, None), purged=s.purged | {q.node},
                       edges=frozenset(e for e in s.edges if q.node not in (e[0], e[2])))
        return s, ans(204), (q.node, "purge", n.rev + 1, None, None)
    if q.op in LIFE:
        nxt = LIFE_TABLE.get((n.state, q.op))
        if nxt is None:
            return s, ans(409, "wrong_state"), None
        node = n._replace(rev=n.rev + 1, state=nxt)
        return write(s, q.node, node), ans(200, rev=node.rev, now=node), (q.node, q.op, node.rev, None, None)
    # A Task command's order, wrong_state then not_a_task then wrong_status, is this build's
    # (tasks.sls:99-123 at the pin); the guide names the codes only.
    if q.op in TASK and "task-kind-first" in s.quirks and (n.kind != "task" or TASK_TABLE.get((n.status, q.op)) is None):
        return s, ans(409, "not_a_task" if n.kind != "task" else "wrong_status"), None
    if n.state == "trashed":
        return s, ans(409, "wrong_state"), None
    if q.op == "replace":
        node = n._replace(rev=n.rev + 1, text=q.arg[0], mentions=q.arg[1], tags=q.arg[2])
        s = s._replace(text_by=put(s.text_by, q.node, maker))
        return (write(s, q.node, node, copy=True, maker=maker), ans(200, rev=node.rev, now=node),
                (q.node, "update", node.rev, None, None))
    if q.op == "move":
        v = verdict(s, q.arg, n.kind, q.node)
        if v != "ok":
            return s, ans(409, REFUSE[v]), None
        node = n._replace(rev=n.rev + 1, parent=q.arg)
        return write(s, q.node, node), ans(200, rev=node.rev, now=node), (q.node, "move", node.rev, None, None)
    assert q.op in TASK, q.op
    if n.kind != "task":
        return s, ans(409, "not_a_task"), None
    nxt = TASK_TABLE.get((n.status, q.op))
    if nxt is None:
        return s, ans(409, "wrong_status"), None
    node = n._replace(rev=n.rev + 1, status=nxt)
    return (write(s, q.node, node, copy=True), ans(200, rev=node.rev, now=node),
            (q.node, q.op, node.rev, None, None))


def same_request(row, q):
    """The guide, "What comes back": the change this request made is judged by the node, the kind of write
    and the If-Match; for a link, by its type and target. Not the body, nor a move's parent."""
    node, op, rev, typ, target = row
    if node != q.node or op != ROW_OP.get(q.op, q.op):
        return False
    if q.op in ("link", "unlink"):
        return (typ, target) == tuple(q.arg)
    return rev == (1 if q.op == "create" else q.pre + 1)


def receive(s, q, maker=None, mark=None):
    """A copy of Q in its job: the ID's lookup first, then the copy's restore mark (MARK, None for none),
    then the work, then the ID kept on the change. A mark that is not the database's is a 412 restored,
    echoed, nothing written; a replay and request_id_reused stand whatever mark is sent (the guide, "The
    restore mark", "The order")."""
    if q.op == "sync":
        return s, Ans(None, "*", "sync", 200, arg=q.arg, mark=s.mark)   # the sync's own read: the mark now
    if q.rid is not None:
        row = get(s.ids, q.rid)
        if row is not None:
            if same_request(row, q):
                return s, Ans(q.rid, q.node, q.op, 200, replayed=True, rev=row[2], now=live(s, q.node),
                              arg=q.arg, mark=s.mark)
            return s, Ans(q.rid, q.node, q.op, 409, "request_id_reused", arg=q.arg, mark=s.mark)
    mark = q.mark if mark is None else mark
    if mark is not None and mark != s.mark:
        return s, Ans(q.rid, q.node, q.op, 412, "restored", arg=q.arg, echo=q.rid is not None,
                      mark=s.mark)
    s2, a, row = work(s, q, q.rid if maker is None else maker)
    if row is not None and q.rid is not None:
        s2 = s2._replace(ids=put(s2.ids, q.rid, row))
        if row[1] not in ("link", "unlink", "purge"):
            s2 = s2._replace(ours=put(s2.ours, (q.node, row[2]), live(s2, q.node)))
    return s2, a


def restored(s, backup):
    """`techo restore` from BACKUP (M1r2): its data, request IDs and ghosts, under a mark the database never
    had; the build (its quirks) is the one running."""
    return backup._replace(mark=s.mark + 1, quirks=s.quirks)


def lookup(s, rid):
    """GET /v1/requests/{id}: (revision, the node now or None once purged), or None: unknown_request."""
    row = get(s.ids, rid)
    return None if row is None else (row[2], live(s, row[0]))


def peer(s, act):
    """Another device's act at the head, through the same work; None when the server would refuse it."""
    what, n = act[0], act[1]
    m = live(s, n)
    if m is None:
        return None
    if what == "edit":
        if m.state == "trashed":
            return None
        s = s._replace(text_by=put(s.text_by, n, "peer"))
        return write(s, n, m._replace(rev=m.rev + 1, text="peer"), copy=True, maker="peer")
    if what == "tag":
        if m.state == "trashed" or act[2] in m.tags:
            return None
        return write(s, n, m._replace(rev=m.rev + 1, tags=m.tags | {act[2]}), copy=True, maker="peer")
    if what in ("link", "unlink"):
        q = Req(None, n, what, None, (act[2], act[3]))
    elif what == "move":
        q = Req(None, n, "move", m.rev, act[2])
    else:
        q = Req(None, n, what, m.rev)
    s2, a, _ = work(s, q, "peer")
    return s2 if a.status in APPLIED else None


# ------------------------------------------------------------------ the client


class Step(NamedTuple):
    op: str                    # create replace move done wontdo reopen archive unarchive trash untrash
    arg: object = None         # purge children recheck; a create's or move's parent, children's target
    seq: int = 0               # its place among every entry queued (a tag command reads it)
    grp: int | None = None     # the compound it belongs to: a folder purge's steps share one


class Sent(NamedTuple):
    """A request as sent: the frozen one, or one given up (D1)."""
    rid: str | None
    step: Step
    e: int | None              # If-Match; None for a create
    body: tuple | None = None  # a create's or replace's (text, mentions, tags)
    landed: Node | None = None  # a given-up ID's: the node its late applied answer showed
    carrier: bool = False      # marked when a tag command's loop finished while this was recorded (H)
    mark: int | None = None    # the mark its copies carry (rule 2): its base's, or the sync's for a create
    was: Node | None = None    # the node as it was when the request was made (rule 5); None for a create


class Rec(NamedTuple):
    kind: str
    base: Node | None = None   # None until the create is answered
    save: tuple | None = None  # the latest save: (text, mentions, tags)
    queue: tuple = ()          # Steps; the content slot is the one with op "replace"
    ph: str = "idle"           # idle out read look stalled refused review dead purged watch stopped
    frozen: Sent | None = None  # out or stalled; a review's request, as sent
    sends: int = 0
    given: tuple = ()          # Sent records given up
    why: str | None = None     # a refusal's code, or a review's reason
    tb: Node | None = None     # a recovery's true base
    head: object = None        # a recovery's head, once read: a Node, or "gone"
    copy: int | None = None    # a revision whose copy is still to read
    k: int = 0                 # freezes so far: the next request ID is the node's name and k + 1
    dep: str | None = None     # promotion: the content step waits for this node's create (E)
    status0: str | None = None  # a Task create's status
    cancelled: bool = False
    settled: bool = False      # a review whose question a late answer answered (H1)
    loops: int = 0             # a folder purge's loops run again after a DELETE refused has_children
    mark: int | None = 0       # the mark of the answer the base was read in (M1r2, rule 1)
    held: bool = False         # its frozen request held back after a sync until the lookup settles it (rule 5)
    took: Sent | None = None   # the request whose landing this recovery took, under the mark synced to then: a
                               # sync before its read is done holds it again (rule 5)
    kept: bool = False         # Dead, kept here only by the person (M3e0): it sends nothing, and can be re-keyed
    rekeyed: str | None = None  # Dead, re-keyed by the person to this new node (M3e0): it keeps its request IDs


class Edge(NamedTuple):
    want: str | None = None    # present, absent, or None: no opinion
    ack: str | None = None
    out: tuple | None = None   # (op, ID): the frozen request
    ph: str = "idle"           # idle, held (409 wrong_state), moot (an end gone)
    rids: tuple = ()           # every ID sent for the edge, for the feed to tell ours (0h)
    seen: tuple = ()           # the ends' (state, revision) when it was held
    kept: bool = False         # its request held back after a sync until the lookup settles it (rule 5)


class Bulk(NamedTuple):
    old: str
    new: str
    seq: int
    started: bool = False
    out: bool = False          # a call is frozen (no request ID: a lost one is simply sent again)
    finished: bool = False     # an answer said left 0, with nothing owed
    owed: bool = False         # the final sweep


class Client(NamedTuple):
    recs: tuple = ()           # ((id, Rec))
    edges: tuple = ()          # ((edge, Edge))
    bulk: Bulk | None = None
    seq: int = 0
    script: int = 0            # user events done
    synced: int | None = 0     # the mark of the last sync (M1r2, rule 3); None: none seen
    left: frozenset = frozenset()   # marks synced away from: an answer showing one is late (rule 4)
    suspect: int | None = None      # an answer showed this mark, not the one synced to: a sync is due, and its
                                    # own read decides (rule 3); None: none due; UNSHOWN: none shown
    sync_sends: int = 0             # the sync's reads sent since it fell due or was resumed
    sync_round: int = 0             # the syncs that fell due; a read carries its own, and only an answer to a
                                    # read of the sync now due decides it (round 4)
    sync_stalled: str | None = None # why the sync stalled, for the person to see and resume: "unanswered", its
                                    # reads sent with no answer that showed the mark; None: not stalled


def rec(c, n):
    return get(c.recs, n)


def setrec(c, n, r):
    return c._replace(recs=put(c.recs, n, r))


def effect(node, st):
    """The base after ST, on the field it targets."""
    if st.op == "create":
        return node._replace(state="active", parent=st.arg)
    if st.op == "move":
        return node._replace(parent=st.arg)
    if st.op in TARGET:
        return node._replace(**{FIELD[st.op]: TARGET[st.op]})
    return node


def steps(r):
    """The node's steps still to do: its frozen one, then its queue."""
    return ((r.frozen.step,) if r.frozen is not None and r.ph in ("out", "stalled") else ()) + r.queue


def projected(c, n):
    r = rec(c, n)
    node = r.base or Node(r.kind, 0, "active", status=r.status0)
    for st in steps(r):
        node = effect(node, st)
    return node


def projected_content(r):
    if r.frozen is not None and r.ph in ("out", "stalled") and r.frozen.step.op in ("create", "replace"):
        return r.frozen.body
    return content(r.base) if r.base is not None else None


def with_slot(c, n):
    """C: the content slot exists whenever the latest save differs from the projected content. It takes
    its place when the difference first appears, and leaves when the difference is gone."""
    r = rec(c, n)
    if r is None or r.ph in ("dead", "purged", "watch", "stopped"):
        return c
    has = any(st.op == "replace" for st in r.queue)
    pc = projected_content(r)
    want = pc is not None and r.save is not None and r.save != pc and not r.cancelled
    if want and not has:
        return setrec(c, n, r._replace(queue=r.queue + (Step("replace", seq=c.seq),)))._replace(seq=c.seq + 1)
    if has and not want:
        return setrec(c, n, r._replace(queue=tuple(st for st in r.queue if st.op != "replace")))
    return c


def known(c, n):
    r = rec(c, n)
    return r is not None and r.base is not None and r.ph not in ("dead", "purged")


def ready(c, p):
    """E: P's create is answered, and P is not trashed in its base, nor about to be: no trash of ours for P
    is queued or out (None is the top level)."""
    return p is None or (known(c, p) and rec(c, p).base.state != "trashed"
                         and not any(st.op == "trash" for st in steps(rec(c, p))))


def sent_into(c, p):
    """A node with a create, move or move-children of ours into P out: P's trash waits for its answer (E)."""
    for i, m in c.recs:
        if i != p and m.frozen is not None and m.ph in ("out", "stalled") \
                and m.frozen.step.op in ("create", "move", "children") and m.frozen.step.arg == p:
            return i
    return None


def condition(c, n, st):
    """"go", "held", or the node the step waits on (E)."""
    r = rec(c, n)
    if st.op == "recheck":
        return "go"
    if r.base is None:
        return "go" if ready(c, st.arg) else st.arg
    if r.base.state == "trashed" and st.op in HELD:
        return "held"
    if st.op in ("move", "children") and not ready(c, st.arg):
        return st.arg
    if st.op == "trash" and sent_into(c, n) is not None:
        return sent_into(c, n)
    if st.op == "replace" and r.dep is not None and not known(c, r.dep):
        return r.dep
    return "go"


def eligible(c, n):
    """(the step to dispatch, None), or (None, why). A step that waits or is held blocks the steps behind
    it, with two exceptions: a move waiting on its new parent lets later replaces and Task commands pass;
    and a held step lets the untrash behind it pass, and a purge with no move-children of its node's own
    ahead of it: the only writes a trashed base takes, so the untrash that releases it can be sent."""
    r = rec(c, n)
    if r.ph != "idle":
        return None, r.ph
    for i, st in enumerate(r.queue):
        why = condition(c, n, st)
        if why == "go":
            return st, None
        if st.op == "move" and why != "held":
            for later in r.queue[i + 1:]:
                if later.op not in PASSES:
                    break
                if condition(c, n, later) == "go":
                    return later, None
                break
        if why == "held":
            loop_ahead = any(x.op == "children" for x in r.queue[:i + 1])
            for later in r.queue[i + 1:]:
                if later.op == "children":
                    loop_ahead = True
                if later.op == "untrash" or (later.op == "purge" and not loop_ahead):
                    return later, None
        return None, why
    return None, "done"


def req_of(n, r, sent):
    if sent.step.op == "create":
        return Req(sent.rid, n, "create", None, (r.kind, sent.step.arg, sent.body, r.status0), sent.mark)
    if sent.step.op == "replace":
        return Req(sent.rid, n, "replace", sent.e, sent.body, sent.mark)
    return Req(sent.rid, n, sent.step.op, sent.e, sent.step.arg, sent.mark)


def freeze(c, n, st):
    """Freeze ST with a new ID, written before the first send; (client, the request)."""
    r = rec(c, n)
    rid = None if st.op == "children" else f"{n}{r.k + 1}"
    body = r.save if st.op in ("create", "replace") else None
    # Rule 2: a write that names a revision carries the mark it was read in; a create the sync's.
    sent = Sent(rid, st, r.base.rev if r.base is not None else None, body,
                mark=r.mark if r.base is not None else c.synced, was=r.base)
    q = tuple(x for x in r.queue if x is not st)
    r = r._replace(ph="out", frozen=sent, sends=1, queue=q, k=r.k + (rid is not None), why=None)
    return setrec(c, n, r), req_of(n, r, sent)


# ---- answers


def drop_given(r, e):
    """D2: every ID given up at E is settled once a write of ours takes E to E + 1."""
    return r._replace(given=tuple(g for g in r.given if g.e != e))


def want(c, edge, value):
    e = get(c.edges, edge, Edge())
    return c._replace(edges=put(c.edges, edge, e._replace(want=value)))


def born(c, n, before, after):
    """G: mentions intents are born when a content write of ours becomes the base."""
    for t in sorted(after - before):
        c = want(c, (n, "mentions", t), "present")
    for t in sorted(before - after):
        c = want(c, (n, "mentions", t), "absent")
    return c


def carries_old(c, sent):
    b = c.bulk
    return b is not None and sent.body is not None and b.old in sent.body[2]


def owe(c, sent):
    """H: a carrier's applied answer that arrives once a call of the loop may have run without it owes
    one more call: while a call is out, or after the loop finished."""
    b = c.bulk
    if b is not None and carries_old(c, sent) and (b.out or (b.finished and sent.carrier)):
        return c._replace(bulk=b._replace(owed=True, finished=False))
    return c


def learnt(c, n, sent):
    """Our write landed: intents are born from its body, and a carrier owes a sweep."""
    r = rec(c, n)
    if sent.step.op in ("create", "replace"):
        before = r.base.mentions if r.base is not None else frozenset()
        c = born(c, n, before, sent.body[1])
    return owe(c, sent)


def settle(c, n):
    """Back to idle; the cancelled create's trash queued; the slot made whole. The base was read under the
    mark synced to (M1r2: written only where it changes)."""
    r = rec(c, n)
    r = r._replace(ph="idle", frozen=None, sends=0, tb=None, head=None, copy=None, why=None, settled=False,
                   **({} if r.mark == c.synced else {"mark": c.synced}),
                   **({} if r.took is None else {"took": None}))
    if r.cancelled and r.base is not None and r.base.state != "trashed" \
            and not any(st.op in ("trash", "purge") for st in r.queue):
        r = r._replace(queue=r.queue + (Step("trash", seq=c.seq),))
        c = c._replace(seq=c.seq + 1)
    return with_slot(setrec(c, n, r), n)


def adopt(c, n, node, sent):
    """Our write is the base: NODE as the answer shows it, with the body we sent."""
    c = learnt(c, n, sent)
    r = rec(c, n)
    if sent.body is not None:
        node = node._replace(text=sent.body[0], mentions=sent.body[1])
    return setrec(c, n, drop_given(r, sent.e)._replace(base=node))


def gone(c, n):
    """A 404 or a replay of a purged node: purged, if a purge of ours was queued; else dead (0c)."""
    r = rec(c, n)
    ph = "purged" if any(st.op == "purge" for st in steps(r)) else "dead"
    return setrec(c, n, r._replace(ph=ph, frozen=None, queue=(), why=None))


def recover(c, n, sent, rev):
    """Our write landed at REV and the head is past it: its copy, or its effect, is the true base."""
    r = drop_given(rec(c, n), sent.e)._replace(took=sent)
    c = learnt(c, n, sent)
    if sent.step.op in COPIES:
        r = r._replace(ph="read", copy=rev, tb=None, head=None)
    else:
        # A move or a lifecycle command keeps no copy (api.md, "Putting a node away", "Folders"):
        # the old base with the command's own effect, at e + 1.
        r = r._replace(ph="read", tb=effect(r.base, sent.step)._replace(rev=rev), head=None, copy=None)
    return setrec(c, n, r._replace(frozen=None, sends=0, why=None))


def judge_mark(c, a):
    """The restore mark's rules 3 and 4 (restore-mark.md), before anything else, from the answer alone.
    None: the answer goes the way it always did (it shows the mark synced to, or none: not covered). Else
    the client after the mark: while a sync is due no answer settles anything, whatever mark it shows; an
    answer of the database a restore replaced settles nothing; one showing another mark, or the first,
    settles nothing either: a sync is due, and its own read decides."""
    if c.suspect is not None:
        return c                                  # set aside: its request stays out, sent again or looked up
    if a.mark is None and a.code == "restored":
        # A restored refusal that shows no mark (a proxy stripped it). To a copy of a write whose base was read
        # before the sync: any database refuses it, as one showing the mark synced to does. Else the
        # database's mark is another, a sign of a restore with no mark to read: a sync is due.
        if not stale_copy(c, a):
            return c._replace(suspect=UNSHOWN, sync_round=c.sync_round + 1)
        a = a._replace(mark=c.synced)
    if a.mark is None:
        return None
    if a.mark in c.left:
        return c                                  # late, from the database a restore replaced (rule 4)
    if a.mark != c.synced:
        # Another mark: this answer may be late, from a database a restore replaced, so its mark is not
        # taken. A sync is due (rule 3).
        return c._replace(suspect=a.mark, sync_round=c.sync_round + 1)
    if a.code != "restored":
        return None
    # A copy refused restored by the database synced to: an old copy, unless its base was read before the
    # sync (the write carried that base's mark): then that node is read again, its request held (rule 3).
    if stale_copy(c, a):
        return hold(c, a.node)
    return c


def stale_copy(c, a):
    """Whether A answers the frozen request of a node whose base was read before the last sync, its copies
    carrying that base's mark: not yet held, still out."""
    r = rec(c, a.node) if a.node != "*" else None
    return (r is not None and r.frozen is not None and r.frozen.rid == a.rid and r.frozen.mark != c.synced
            and not r.held and r.ph in ("out", "stalled"))


def hold(c, n):
    """Rule 5: N's frozen request, sent with the old mark, is held back: neither sent nor merged until the
    database now serving settles it. The head is read again, then the lookups; given-up IDs are asked anew."""
    r = rec(c, n)
    return setrec(c, n, r._replace(ph="read", held=True, head=None, copy=None, tb=r.base,
                                   given=tuple(g._replace(landed=None) for g in r.given)))


def read_again(r):
    """A recovery (the give-up rule's read or look) the sync met: its head, any copy and any landing it learnt were
    read under the old mark, so none is used. Every given-up ID is asked anew. A landing it took is a
    request sent with the old mark (rule 5): held again, its step frozen again, the head read and the
    lookup asked under the new mark; sent again on the node as it was, else rebased as after a 412. Else
    the head is read again from the base, as after a 412."""
    given = tuple(g._replace(landed=None) for g in r.given)
    if r.took is not None:
        return r._replace(ph="read", held=True, frozen=r.took, took=None, sends=0, head=None, copy=None,
                          tb=r.base, given=given)
    if r.base is None:
        # A create's recovery (the M1r2 review, round 4): it has no base to read from. Rule 5 as for any
        # request of the old mark: every given-up ID is asked anew, then the node read under the new mark
        # (`look`); with none to ask, the create's step goes again with the new mark.
        return r._replace(ph="look" if given else "idle", head=None, copy=None, tb=None, given=given)
    return r._replace(ph="read", head=None, copy=None, tb=r.base, given=given)


def step_kind(r):
    """The kind of step a record holds or recovers: its frozen request's, a landing it took, its queue's
    first, or its first given-up ID's; "none" when it holds none."""
    sent = r.frozen or r.took
    if sent is not None:
        return sent.step.op
    if r.queue:
        return r.queue[0].op
    return r.given[0].step.op if r.given else "none"


def sync(c, mark):
    """Rule 5, once the sync's read showed a restore (rule 3): MARK is the one now synced to. Every frozen
    request sent with the old mark is held back, and so is every edge's request; a tag command's call goes
    again with the new mark, as calls always do. A recovery under way keeps nothing read under the old
    mark: it reads again from its base, every given-up ID asked anew."""
    for n, r in c.recs:
        COVER[(r.ph, step_kind(r))] += 1
    for n, r in c.recs:
        if r.frozen is not None and r.ph in ("out", "stalled") and r.frozen.mark != mark:
            c = hold(c, n)
        elif r.ph in ("read", "look") and not r.held:
            c = setrec(c, n, read_again(r))
        elif any(g.landed is not None for g in r.given):
            # A landing of a given-up ID learnt from the replaced database (a refused or resting record's): it
            # is asked anew under the new mark, as every other (round 4, S3-3).
            c = setrec(c, n, r._replace(given=tuple(g._replace(landed=None) for g in r.given)))
    for edge, e in c.edges:
        if e.out is not None:
            c = c._replace(edges=put(c.edges, edge, e._replace(kept=True)))
    return c


def synced_read(c, a):
    """The sync's own read (rule 3), sent after the answer that showed another mark was received, so served
    after it: the mark it shows is the database's since. The mark synced to: that answer was late, made by
    a database a restore replaced: its mark is left. None held: the first mark, taken. Another: a restore,
    synced to."""
    if c.suspect is None or a.mark is None or a.arg != c.sync_round:
        # A read no sync is due for, or one that shows no mark (sent again within its budget), or one of an
        # earlier sync, served before the answer that brought this one: nothing decided.
        return c
    d = c._replace(suspect=None, synced=a.mark, left=leave(c.left, c.suspect, c.synced, a.mark),
                   sync_sends=0, sync_stalled=None)
    if c.synced is None or a.mark == c.synced:
        return d
    return sync(d, a.mark)


def leave(left, shown, synced, mark):
    """The marks left once the sync's read showed MARK: the one the answer that brought the sync SHOWED and
    the one SYNCED to before, unless either is MARK, the database's now. One rule for the first mark, the same
    mark and a restore (restore-mark.md, `write-marks-left`)."""
    return frozenset((left | {shown, synced}) - {mark, None, UNSHOWN})


def unjudged(c, a):
    """Whether the client sets A aside for its mark alone: any answer while a sync is due; one synced away
    from, or another than (or a first before) the one synced to; a 412 restored with no mark shown, to a copy
    with the mark synced to. From the client's record and the answer, as the client judges it."""
    if c.suspect is not None:
        return True
    if a.mark is None:
        return a.code == "restored" and not stale_copy(c, a)
    return a.mark in c.left or a.mark != c.synced


def on_answer(c, a):
    """A delivered answer, judged from itself and the client alone."""
    if a.op == "sync":
        return synced_read(c, a)
    marked = judge_mark(c, a)
    if marked is not None:
        return marked     # an answer showing the new mark is not taken here: the held request's lookup finds it
    if a.op == "rename":
        return on_bulk(c, a)
    if a.op in ("link", "unlink"):
        return on_edge(c, a)
    n = a.node
    r = rec(c, n)
    if r is None or r.ph in ("dead", "purged", "stopped"):
        return c                                  # E5: nothing more
    applied = a.status in APPLIED or a.replayed
    if r.frozen is not None and r.frozen.rid == a.rid and r.ph in ("out", "stalled"):
        if a.op == "children":
            return on_children(c, n, a)
        return on_live(c, n, a)
    if not applied or a.rid is None:
        return c                                  # a retired ID's refusal or 412 is no news
    if r.ph == "review" and r.frozen is not None and r.frozen.rid == a.rid:
        return learn_review(c, n, a, r.frozen)
    mine = [g for g in r.given if g.rid == a.rid]
    if mine:
        return on_late(c, n, a, mine[0])
    return c


def on_live(c, n, a):
    r = rec(c, n)
    sent = r.frozen
    if a.status == 409 and a.code == "request_id_reused":
        return setrec(c, n, r._replace(ph="stopped", why=a.code, frozen=None))
    if a.replayed and a.now is None:
        return gone(c, n)
    if a.status in APPLIED or a.replayed:
        if a.op == "purge":
            return setrec(c, n, r._replace(ph="purged", frozen=None, queue=()))
        if a.replayed and a.now.rev != a.rev:
            return recover(c, n, sent, a.rev)
        return settle(adopt(c, n, a.now, sent), n)
    if a.status == 412:
        # Echoed: final. It did not land and never will.
        r = r._replace(frozen=None, sends=0, queue=(sent.step,) + r.queue)
        if sent.step.op == "create":
            # The ID is in use: the give-up rule asks about every given-up ID, with no head read first.
            return setrec(c, n, r._replace(ph="look" if r.given else "review", why=None if r.given else "identity"))
        return setrec(c, n, r._replace(ph="read", tb=r.base, head=None))
    if a.status == 404:
        return gone(c, n)
    if a.status == 409 and a.code == "has_children" and sent.step.grp is not None and r.loops < BUDGET:
        # A folder purge's DELETE refused: a child arrived after the loop. Its ID is given up (D1), and the
        # loop goes back ahead of it, untrash first, within the attempt budget; the node does not rest Refused.
        g = sent.step.grp
        again = (Step("untrash", grp=g), Step("children", sent.step.arg, grp=g), Step("trash", grp=g))
        r = r._replace(ph="idle", frozen=None, sends=0, queue=again + (sent.step,) + r.queue,
                       given=r.given + ((sent,) if sent.rid is not None else ()), loops=r.loops + 1)
        return with_slot(setrec(c, n, r), n)
    if a.status == 409:
        r = r._replace(ph="refused", why=a.code, frozen=None, sends=0, queue=(sent.step,) + r.queue,
                       given=r.given + ((sent,) if sent.rid is not None else ()))
        return with_slot(setrec(c, n, r), n)
    raise AssertionError(f"no rule for {a}")


def learn_review(c, n, a, sent):
    """A review learns from a late answer and stays: unresolved becomes settled (H1)."""
    r = rec(c, n)
    if a.replayed and a.now is None:
        return gone(c, n)
    c = learnt(c, n, sent)
    tb = a.now if not a.replayed or a.now.rev == a.rev else None
    if tb is not None and sent.body is not None:
        tb = tb._replace(text=sent.body[0], mentions=sent.body[1])
    copy = a.rev if tb is None and sent.step.op in COPIES else None
    if tb is None and copy is None:
        tb = effect(r.base, sent.step)._replace(rev=a.rev)
    queue = tuple(st for st in r.queue if st != sent.step)
    return setrec(c, n, r._replace(settled=r.why == "unresolved" or r.settled, tb=tb, copy=copy,
                                   queue=queue, frozen=None, took=sent))


def on_late(c, n, a, g):
    """A late applied answer or replay for a given-up ID (E1, E2)."""
    r = rec(c, n)
    if a.replayed and a.now is None:
        return gone(c, n)
    if r.ph in OPEN:
        # Marked landed; the give-up rule uses it after the frozen request's 412.
        node = a.now if not a.replayed or a.now.rev == a.rev else None
        mark = node if node is not None else effect(r.base, g.step)._replace(rev=a.rev) if r.base else None
        given = tuple(x._replace(landed=mark or x.landed) if x.rid == g.rid else x for x in r.given)
        return owe(setrec(c, n, r._replace(given=given)), g)
    if r.ph == "review":
        return setrec(c, n, r._replace(settled=r.why in ("unresolved", "identity") or r.settled))
    # At rest: idle, refused, watch. That write is the base; the refused step's own landing ends it (H3).
    # Another step's refusal stands (H2): a cancelled step's ID landing late does not free it.
    own = bool(r.queue) and r.queue[0] == g.step
    stays = r.ph == "refused" and not own
    if stays and a.replayed and a.now.rev != a.rev:
        # Marked landed, as while a request is out: the retry's 412 and the give-up rule recover it.
        given = tuple(x._replace(landed=effect(r.base, g.step)._replace(rev=a.rev)) if x.rid == g.rid else x
                      for x in r.given)
        return owe(setrec(c, n, r._replace(given=given)), g)
    queue = r.queue[1:] if own else r.queue
    if r.base is None:
        queue = tuple(st for st in queue if st.op != "create")
    c = setrec(c, n, r._replace(queue=queue, ph="idle", why=None, given=() if r.base is None else r.given))
    if a.replayed and a.now.rev != a.rev:
        return recover(c, n, g, a.rev)
    c = settle(adopt(c, n, a.now, g), n)
    return setrec(c, n, rec(c, n)._replace(ph="refused", why=r.why)) if stays else c


def on_children(c, n, a):
    # The answer names no child, and an earlier call's answer may have been lost with no request ID to
    # replay it: whatever it answers, the queue re-checks every child it holds under the folder (E, I).
    for i, m in c.recs:
        if m.base is not None and m.base.parent == n and m.ph not in ("dead", "purged", "watch") \
                and not any(x.op == "recheck" for x in m.queue):
            c = setrec(c, i, m._replace(queue=(Step("recheck"),) + m.queue))
    r = rec(c, n)
    st = r.frozen.step
    if a.status == 200:
        moved, left = a.extra
        r = r._replace(ph="idle", frozen=None, sends=0)
        if moved > 0:
            return setrec(c, n, r._replace(queue=(st,) + r.queue))   # call until moved is 0
        if left > 0:
            return setrec(c, n, r._replace(ph="review", why="has_children", queue=(st,) + r.queue))
        return setrec(c, n, r)
    return on_live(c, n, a)


# ---- reads, lookups and Decide


def unsettled(r):
    e = r.base.rev if r.base is not None else None
    return [g for g in r.given if g.e == e]


def read(w, n):
    """Atomic: read our write's copy if it is still to read, then the head. Held after a sync: the head,
    then the lookups (rule 5)."""
    c, s = w.client, w.server
    r = rec(c, n)
    if r.held:
        head = live(s, n)
        return setrec(c, n, r._replace(ph="look", head=head if head is not None else "gone"))
    if r.copy is not None:
        got = get(s.copies, (n, r.copy)) if live(s, n) is not None else None
        if got is None:
            return gone(c, n)                      # a content write always keeps its copy: purged
        r = r._replace(tb=got, copy=None)
    head = live(s, n)
    r = r._replace(head=head if head is not None else "gone")
    c = setrec(c, n, r)
    if head is not None and r.tb is not None and unsettled(r) and r.tb.rev == (r.base.rev if r.base else 0):
        return setrec(c, n, r._replace(ph="look"))
    return decide(c, n)


def look_held(w, n):
    """Rule 5, after the head read under the new mark: one lookup, every given-up ID's first, then the
    frozen request's. Found: it landed, the backup held it. unknown_request: it never lands, because every
    copy carried a mark (rule 2). Then the node as it was, the same request again, its ID, with the new
    mark; else lost to the restore: as after a 412. A request with no ID (move-children) is only judged by
    the node."""
    c, s = w.client, w.server
    r = rec(c, n)
    pending = [g for g in r.given if g.landed is None and g.rid is not None]
    if pending:
        g = pending[0]
        found = lookup(s, g.rid)
        if found is None:
            return setrec(c, n, r._replace(given=tuple(x for x in r.given if x.rid != g.rid)))
        mark = found[1] if found[1] is not None else (effect(r.base, g.step)._replace(rev=found[0]) if r.base
                                                        else Node("note", found[0], "active"))
        return setrec(c, n, r._replace(given=tuple(x._replace(landed=mark) if x.rid == g.rid else x
                                                    for x in r.given)))
    sent = r.frozen
    landed = [g for g in r.given if g.landed is not None]
    if landed:
        # A given-up write landed: it took the base's revision; the held request never lands. The give-up rule reads.
        r = r._replace(held=False, frozen=None, sends=0, queue=(sent.step,) + r.queue, ph="look")
        return setrec(c, n, r)
    found = lookup(s, sent.rid) if sent.rid is not None else None
    if found is not None:
        r = r._replace(held=False)
        c = setrec(c, n, r)
        if found[1] is None:
            return gone(c, n)
        if sent.step.op == "create":
            r = r._replace(ph="read", copy=1, head=None, frozen=None, sends=0, took=sent)
            return learnt(setrec(c, n, r), n, sent)
        return recover(c, n, sent, found[0])
    head = r.head if r.head != "gone" else None
    if (head is None and sent.was is None and n not in s.purged) if sent.step.op == "create" else head == sent.was:
        # The node as it was: sent again as it is, with the new mark, from that revision read again.
        return setrec(c, n, r._replace(ph="out", held=False, sends=0, head=None, tb=None,
                                       frozen=sent._replace(mark=c.synced), mark=c.synced))
    r = r._replace(held=False, frozen=None, sends=0, queue=(sent.step,) + r.queue)
    if sent.step.op == "create":
        return setrec(c, n, r._replace(ph="review", why="identity"))   # a node none of our IDs made
    return decide(setrec(c, n, r._replace(tb=sent.was)), n)


def ask_edge(w, edge):
    """Rule 5 for an edge's request held after a sync: the lookup. Found: it landed. unknown_request: it
    never lands; a link names no revision, so it goes again as it is, with the new mark."""
    c, s = w.client, w.server
    e = get(c.edges, edge)
    found = lookup(s, e.out[1])
    if found is not None:
        e = e._replace(out=None, kept=False, ack="present" if e.out[0] == "link" else "absent")
    else:
        e = e._replace(kept=False)
    return c._replace(edges=put(c.edges, edge, e))


def look(w, n):
    """The give-up rule, one lookup: about the first given-up ID at the base still unsettled."""
    c, s = w.client, w.server
    r = rec(c, n)
    if r.held:
        return look_held(w, n)
    g = unsettled(r)[0]
    found = (g.landed.rev if g.landed is not None else 1, None) if g.landed is not None else lookup(s, g.rid)
    if found is None:
        r = r._replace(given=tuple(x for x in r.given if x.rid != g.rid))   # asked after: never
        c = setrec(c, n, r)
        if unsettled(r):
            return c
        if r.base is None:
            # No ID of ours made the node. Its 412 said a node is there: none of ours (identity). Unless a
            # sync sent this create back here and the database now serving has none, nor ever purged it:
            # then the 412 was the replaced database's, and the create goes again (rule 5, round 4).
            if live(s, n) is None and n not in s.purged:
                return setrec(c, n, r._replace(ph="idle", head=None))
            return setrec(c, n, r._replace(ph="review", why="identity"))
        return decide(c, n)
    rev = found[0]
    queue = r.queue[1:] if r.queue and r.queue[0] == g.step else r.queue
    if r.base is None:
        # A given-up create made the node: ours. Read revision 1, then the head.
        r = r._replace(given=(), ph="read", copy=1, head=None, queue=tuple(x for x in queue if x.op != "create"),
                       took=g)
        return learnt(setrec(c, n, r), n, g)
    c = learnt(c, n, g)
    r = drop_given(rec(c, n), g.e)._replace(queue=queue)
    if g.step.op in COPIES:
        got = get(s.copies, (n, rev))
        if got is None:
            return gone(setrec(c, n, r), n)
        tb = got
    else:
        tb = effect(r.base, g.step)._replace(rev=rev)
    return decide(setrec(c, n, r._replace(tb=tb)), n)


def project_field(tb, sts, f):
    node = tb
    for st in sts:
        node = effect(node, st)
    return getattr(node, f)


def scalar(base, local, remote):
    if local == base:
        return remote
    if remote == base or local == remote:
        return local
    return None


def merge_tags(base, local, remote):
    """Set membership, one name at a time: changed on one side wins."""
    return frozenset(t for t in base | local | remote
                     if ((t in local) if (t in local) != (t in base) else (t in remote)))


STATS = Counter()  # what the explorations reach, printed
COVER = Counter()  # (phase, step kind) of each record a sync's restore met (the M1r2 review, round 4)
ENDS = Counter()   # the named ends drained nodes rest in
DECIDED = []     # (node, true base, head, queue) of each Decide, for the checks: never read by the client


def decide(c, n):
    """D: the rebase of the queue onto the head, field by field; the content by 0c's merge."""
    r = rec(c, n)
    tb, h = r.tb, r.head
    DECIDED.append((n, tb, h, r.queue))
    if h == "gone":
        return gone(c, n)
    keep = list(r.queue)
    for f in ("state", "parent", "status"):
        on = [st for st in keep if FIELD.get(st.op) == f]
        if not on:
            continue                               # the head's value is adopted
        if getattr(h, f) == getattr(tb, f):
            continue                               # the steps are kept
        if getattr(h, f) == project_field(tb, on, f):
            keep = [st for st in keep if st not in on]   # the steps are satisfied
            continue
        return setrec(c, n, r._replace(ph="review", why=f, settled=False))
    save = r.save
    if save is not None:
        text = scalar((tb.text, tb.mentions), save[:2], (h.text, h.mentions))
        if text is None:
            return setrec(c, n, r._replace(ph="review", why="prose", settled=False))
        save = (text[0], text[1], merge_tags(tb.tags, save[2], h.tags))
    r = r._replace(base=h, save=save, queue=tuple(keep), given=())
    return settle(setrec(c, n, r), n)


# ---- links


def base_state(c, n):
    r = rec(c, n)
    return r.base.state if r is not None and r.base is not None else None


def edge_condition(c, edge, e):
    """go, held, or the end waited on (E)."""
    src, _, tgt = edge
    for x in (src, tgt):
        if not known(c, x):
            return x
    if e.want == "present" and "trashed" in (base_state(c, src), base_state(c, tgt)):
        return "held"                              # a new link on a trashed base
    return "go"


def ends_now(c, edge):
    return tuple((rec(c, x).base.state, rec(c, x).base.rev) if known(c, x) else None for x in (edge[0], edge[2]))


def edge_next(c, edge, e):
    """The request to freeze for the edge, or None."""
    if e.out is not None or e.want is None or e.want == e.ack or e.ph == "moot":
        return None
    if e.ph == "held" and ends_now(c, edge) == e.seen:
        return None                                # 409 wrong_state: held until either end's state changes
    if edge_condition(c, edge, e) != "go":
        return None
    return "link" if e.want == "present" else "unlink"


def freeze_edge(c, edge, op):
    e = get(c.edges, edge)
    rid = f"{edge[0]}>{edge[2]}{len(e.rids) + 1}"
    e = e._replace(out=(op, rid), ph="idle", rids=e.rids + (rid,), seen=())
    # A link names no revision: it carries the mark of the last sync (rule 2).
    return c._replace(edges=put(c.edges, edge, e)), Req(rid, edge[0], op, None, (edge[1], edge[2]), c.synced)


def on_edge(c, a):
    edge = (a.node, a.arg[0], a.arg[1])
    e = get(c.edges, edge)
    if e is None or e.out is None or e.out[1] != a.rid:
        return c                                   # a late copy: the record keeps its ID for 0h
    op = e.out[0]
    if a.status in APPLIED or a.replayed or (a.status == 404 and op == "unlink"):
        e = e._replace(out=None, ack="present" if op == "link" else "absent")
    elif a.status == 404:
        e = e._replace(out=None, ph="moot")        # an end is gone: the edge is moot
    elif a.status == 409 and a.code == "wrong_state":
        e = e._replace(out=None, ph="held", seen=ends_now(c, edge))
    else:
        raise AssertionError(f"no rule for {a}")
    if e.kept:
        e = e._replace(kept=False)                 # settled by an answer showing the mark synced to (rule 5)
    return c._replace(edges=put(c.edges, edge, e))


# ---- bulk tag commands


def barrier(c):
    """H: the node steps queued before the command that can move. A blocked one does not hold it."""
    b = c.bulk
    for n, r in c.recs:
        before = [st for st in steps(r) if st.seq < b.seq and st.op not in ("recheck",)]
        if not before:
            continue
        if r.ph in ("out", "read", "look"):
            return n
        if r.ph == "idle" and eligible(c, n)[0] is not None:
            return n
    return None


def bulk_next(c):
    b = c.bulk
    if b is None or b.out or (b.finished and not b.owed):
        return False
    return b.started or barrier(c) is None


def on_bulk(c, a):
    b = c.bulk
    if b is None or not b.out:
        return c
    _, left = a.extra
    if left > 0 or b.owed:
        return c._replace(bulk=b._replace(out=False, owed=False))
    b = b._replace(out=False, finished=True)
    c = c._replace(bulk=b)
    for n, r in c.recs:                            # mark what was recorded before the loop finished
        def mark(x):
            return x._replace(carrier=True) if carries_old(c, x) else x
        r = r._replace(frozen=mark(r.frozen) if r.frozen else None, given=tuple(mark(g) for g in r.given))
        c = setrec(c, n, r)
    return c


# ------------------------------------------------------------------ user commands


def body(text, mentions=(), tags=()):
    return (text, frozenset(mentions), frozenset(tags))


def holds_purge(r):
    return any(st.op == "purge" for st in steps(r))


def dependants(c, n):
    """Other nodes whose queued steps depend on N (E), and edges that wait on it."""
    out = []
    for i, r in c.recs:
        if i == n:
            continue
        for st in steps(r):
            if st.op in ("create", "move", "children") and st.arg == n:
                out.append(i)
        if r.dep == n and any(st.op == "replace" for st in r.queue):
            out.append(i)
    return out


def parent_trashed(c, p):
    """O2 (the owner's decision, 2026-12-19): a folder P in the server's trash as the client knows it, its
    projected state trashed: its base trashed with no untrash of ours queued, or a trash of ours queued. A
    create or a move into it is refused at the command; one queued before P was trashed still waits (E)."""
    return projected(c, p).state == "trashed"


def make_refused(c, kind, parent):
    """A node of KIND made under PARENT is refused at the command: PARENT is none of ours, cannot hold KIND,
    has a purge queued, or is in the server's trash as the client knows it (O2). The top level refuses
    nothing."""
    if parent is None:
        return False
    pr = rec(c, parent)
    return pr is None or kind not in HOLDS[pr.kind] or holds_purge(pr) or parent_trashed(c, parent)


def precheck(c, n, op, arg=None):
    """A step invalid in the projected state is refused at the command, not queued (C). The reason, or
    None."""
    r = rec(c, n)
    if r is None or r.ph in ("dead", "purged", "watch", "stopped"):
        return "no node"
    if holds_purge(r):
        return "a purge is queued"
    p = projected(c, n)
    if op == "move":
        if p.state == "trashed":
            return "trashed"
        if arg is not None:
            if rec(c, arg) is None or holds_purge(rec(c, arg)):
                return "no parent"
            q = projected(c, arg)
            if r.kind not in HOLDS[q.kind]:
                return "kind"
            if parent_trashed(c, arg):
                return "parent trashed"
            x, seen = arg, set()
            while x is not None and x not in seen:
                if x == n:
                    return "loop"
                seen.add(x)
                x = projected(c, x).parent if rec(c, x) else None
        return None
    if op in TASK:
        if r.kind != "task":
            return "not a Task"
        if p.state == "trashed":
            return "trashed"
        return None if TASK_TABLE.get((p.status, op)) else "status"
    if op in LIFE:
        return None if LIFE_TABLE.get((p.state, op)) else "state"
    if op in ("purge", "folder-purge") and dependants(c, n):
        return "depended on"                       # T2: the same rule cancel uses
    if op == "purge":
        return None if p.state == "trashed" else "state"
    if op == "folder-purge":
        return None if r.kind in FOLDERS else "kind"
    return None


def offered(r):
    """D4 (M3e0): re-key and keep-local are offered on a Dead node this client knew (it has a base), not yet
    re-keyed: never a node gone only by a 404 it did not take as its end (a late copy's, a link's), nor one
    of our own purge. The model's Dead is an echoed 404 to a write of ours, a replay naming a purged node, or
    a recovery read's 404, which the 0c models take straight to Dead, standing for a read tombstone then the
    feed's purge row (note-upload.md). D4 offers on that read's 404 only once the purge row comes: the
    shell's twin must not offer on the read alone. The feed's purge row itself is not modelled here."""
    return r is not None and r.ph == "dead" and r.base is not None and r.rekeyed is None


def queue_step(c, n, st):
    r = rec(c, n)
    c = setrec(c, n, r._replace(queue=r.queue + (st._replace(seq=c.seq),)))
    return c._replace(seq=c.seq + 1)


def user(c, ev):
    """A user command; None when it cannot be given in this state. A command the projected state refuses
    is given and changes nothing (it is refused at the command)."""
    what = ev[0]
    if what == "make":
        _, n, kind, parent, b, status = ev
        if make_refused(c, kind, parent):
            return c
        c = setrec(c, n, Rec(kind, save=b, status0=status, mark=c.synced))   # no base: the sync's mark, kept
        return queue_step(c, n, Step("create", parent))
    if what == "save":
        _, n, b = ev
        r = rec(c, n)
        if r is not None and r.ph == "watch":
            # A watched create was cancelled by the person: its edit is kept in the file and never sent, so
            # the watch keeps its one job, a trash if a copy of the create landed.
            return c
        if r is not None and r.ph == "dead" and r.rekeyed is None:
            # M3e0 (D4): a save after the purge, or after keep-local, is taken as the latest save and sends
            # nothing: nothing is queued for a Dead node (the upload table's `dead save`). A re-key carries it.
            return setrec(c, n, r._replace(save=b))
        if r is None or r.ph in ("dead", "purged", "stopped") or r.cancelled:
            return None
        c = setrec(c, n, r._replace(save=b))
        for t in sorted(b[1]):                     # related lives in a property: born at the save (G)
            pass
        return with_slot(c, n)
    if what == "relate":
        _, a, b, value = ev
        if a == b:
            return c                               # a self-link is refused at the command
        return want(c, (a, "related", b), value)
    if what == "promote":
        # One transaction: the Task's create queued, the Note's stripped save, and the dependency.
        _, s, t, parent, sbody, tbody = ev
        c = setrec(c, t, Rec("task", save=tbody, status0="TODO", mark=c.synced))
        c = queue_step(c, t, Step("create", parent))
        r = rec(c, s)
        c = setrec(c, s, r._replace(save=sbody, dep=t))
        return with_slot(c, s)
    if what in ("move",) + TASK + LIFE + ("purge",):
        n = ev[1]
        arg = ev[2] if what == "move" else None
        if precheck(c, n, what, arg) is not None:
            return c
        return queue_step(c, n, Step(what, arg))
    if what == "folder-purge":
        # On the guide alone: untrash first if trashed, then move-children until moved is 0, then trash,
        # then DELETE. The guide says children may be moved out of a trashed folder, not that move-children
        # runs on one. The purge step keeps the loop's target, should its DELETE send the loop back.
        n = ev[1]
        if precheck(c, n, what) is not None:
            return c
        p, g = projected(c, n), c.seq
        if p.state == "trashed":
            c = queue_step(c, n, Step("untrash", grp=g))
        c = queue_step(c, n, Step("children", p.parent, grp=g))
        c = queue_step(c, n, Step("trash", grp=g))
        return queue_step(c, n, Step("purge", p.parent, grp=g))
    if what == "cancel":
        return cancel(c, ev[1])
    if what == "retry":
        r = rec(c, ev[1])
        if r is None or r.ph != "refused":
            return None
        return setrec(c, ev[1], r._replace(ph="idle", why=None))
    if what == "resolve":
        return None                                # needs the server: see resolve()
    if what == "rename":
        _, old, new = ev
        return c._replace(bulk=Bulk(old, new, c.seq), seq=c.seq + 1)
    if what == "rekey":
        # M3e0 (D1 to D4): O, Dead, published again as a new node N, made as a `make` is: O's latest save, kind
        # and parent, refused at the command where a make would be (O2). O stays Dead, marked re-keyed to N,
        # with its record and request IDs. What names O (a child's parent, an edge) stays lost: D2(a).
        _, o, n = ev
        r = rec(c, o)
        if not offered(r) or rec(c, n) is not None:
            return None
        parent = r.base.parent
        if make_refused(c, r.kind, parent):
            return c
        c = setrec(c, o, r._replace(rekeyed=n))
        c = setrec(c, n, Rec(r.kind, save=r.save, status0=r.base.status, mark=c.synced))
        return queue_step(c, n, Step("create", parent))
    if what == "keep":
        # M3e0: kept here only, an end that sends nothing, from which a re-key stays possible.
        r = rec(c, ev[1])
        if not offered(r) or r.kept:
            return None
        return setrec(c, ev[1], r._replace(kept=True))
    raise AssertionError(f"no user command {ev}")


def cancel(c, n):
    """F: the user cancels a create, a refused step, or an orphaned one."""
    r = rec(c, n)
    if r is None or r.cancelled:
        return None
    if r.ph == "refused" and r.queue and r.queue[0].op != "create":
        # A refused step that is no create: dropped, with the rest of its compound. Its given-up ID stays,
        # the node Unsettled until a late answer, the give-up rule or the feed settles it. A folder purge's remaining
        # loop, trash and DELETE go with it, and nothing untrashes or trashes the folder on its own: it stays
        # as the compound left it, which the user sees.
        head = r.queue[0]
        rest = tuple(st for st in r.queue[1:] if head.grp is None or st.grp != head.grp)
        return with_slot(setrec(c, n, r._replace(ph="idle", why=None, queue=rest)), n)
    if r.ph == "review" and r.why == "orphaned" and r.base is not None:
        rest = tuple(st for st in r.queue if not lost(c, depends(r, st)))
        return with_slot(setrec(c, n, r._replace(ph="idle", why=None, queue=rest)), n)
    if r.base is not None:
        return None
    if r.ph == "review":
        return cancel_review(c, n)
    if dependants(c, n):
        return c                                   # refused while another node's step depends on it
    if r.ph == "idle" and r.frozen is None and not r.given and r.k == 0:
        return c._replace(recs=put(c.recs, n, None))   # never left: nothing is owed
    if r.ph in ("refused", "idle") and r.frozen is None:
        return setrec(c, n, r._replace(ph="watch", queue=(), cancelled=True, save=None))
    return setrec(c, n, r._replace(cancelled=True, queue=tuple(st for st in r.queue if st.op != "replace")))


def cancel_review(c, n):
    """F, a create in review. Never sent: dropped. `identity`, not settled: the node is not ours, dropped.
    `unresolved`, not settled: a copy of ours may have made it, so a watch keeps the frozen and given-up IDs.
    `orphaned`, the create sent before: F's row for a create refused or holding given-up IDs with nothing
    frozen, as a refused one: holding given-up IDs, a watch keeps them, for a copy may have landed before its
    parent was lost (and been moved out since); holding none, every copy it sent is settled as never landing,
    and it is dropped. Anything else is ours: the review ends as it would, by the queue's re-check if
    settled, and the trash follows. Its dependants are orphaned in every case."""
    r = rec(c, n)
    deps = dependants_on(c, n)
    if r.k == 0 and r.frozen is None and not r.given:
        c = c._replace(recs=put(c.recs, n, None))
    elif r.why == "identity" and not r.settled:
        c = c._replace(recs=put(c.recs, n, None))
    elif r.why == "orphaned" and r.frozen is None:
        if r.given:
            c = setrec(c, n, r._replace(ph="watch", queue=(), cancelled=True, save=None))
        else:
            c = c._replace(recs=put(c.recs, n, None))
    elif r.why == "unresolved" and not r.settled:
        given = r.given + ((r.frozen,) if r.frozen is not None else ())
        c = setrec(c, n, r._replace(ph="watch", given=given, frozen=None, queue=(), cancelled=True, save=None))
    else:
        c = setrec(c, n, r._replace(cancelled=True, queue=tuple(st for st in r.queue if st.op != "replace")))
    return orphan(c, deps)


def orphan(c, nodes):
    for i in sorted(set(nodes)):
        if rec(c, i) is not None and rec(c, i).ph == "idle":
            c = setrec(c, i, rec(c, i)._replace(ph="review", why="orphaned"))
    return c


def depends(r, st):
    """The node a step waits on by E, or None."""
    if st.op in ("create", "move", "children"):
        return st.arg
    return r.dep if st.op == "replace" else None


def lost(c, x):
    """A node others may wait on that will never meet a condition: gone, Purged, Dead or watched."""
    if x is None:
        return False
    r = rec(c, x)
    return r is None or r.ph in ("purged", "dead", "watch")


def orphan_waiters(c):
    """When a node others wait on is lost, each waiter becomes an orphaned review, which the user resolves
    by cancelling or re-pointing it; and each edge with that end is moot."""
    for n, r in c.recs:
        if r.ph == "idle" and any(lost(c, depends(r, st)) for st in r.queue):
            c = setrec(c, n, r._replace(ph="review", why="orphaned"))
    for edge, e in c.edges:
        if e.ph != "moot" and e.out is None and (lost(c, edge[0]) or lost(c, edge[2])):
            c = c._replace(edges=put(c.edges, edge, e._replace(ph="moot")))
    return c


def dependants_on(c, n):
    out = []
    for i, r in c.recs:
        if any(st.op in ("create", "move", "children") and st.arg == n for st in steps(r)) or r.dep == n:
            out.append(i)
    return out


def resolve(w, n):
    """J: the person resolves a review, taking the head as it is now: the steps on the field in question
    are dropped, the others kept."""
    c, s = w.client, w.server
    r = rec(c, n)
    if r is None or r.ph != "review" or r.settled:
        return None
    head = live(s, n)
    if head is None:
        return gone(c, n)
    if r.why == "orphaned":
        return None
    if r.why == "has_children":
        return setrec(c, n, r._replace(ph="idle", why=None))
    queue = tuple(st for st in r.queue if FIELD.get(st.op) != r.why and st.op != "create")
    save = r.save if r.why != "prose" else content(head)
    r = r._replace(base=head, queue=queue, save=save, given=(), frozen=None, tb=None, head=None, why=None)
    return settle(setrec(c, n, r), n)


# ------------------------------------------------------------------ the world


class World(NamedTuple):
    server: Server
    client: Client
    wire: tuple = ()           # messages, a multiset in canonical order
    peered: tuple = ()         # peer acts done
    losses: int = 0
    crashes: int = 0
    # Ghosts, for the checks.
    swept: tuple = ()          # ((folder, (moved, left))): the last move-children answer taken
    old_frozen: frozenset = frozenset()    # IDs frozen with the old tag in their raw tags
    fin: frozenset | None = None           # those, when the loop finished: the carriers
    decided: tuple | None = None           # (node, If-Match, what Decide used) of a Decide this step
    refused: frozenset = frozenset()       # (node, step) refused, with no retry since: never sent on its own
    trashed_at: tuple = ()                 # ((node, the place of our trash step that the server applied))
    # M1r2: a backup of the server, once; whether it was restored from it, a fresh mark. After a restore
    # the checks are restore_check's.
    backup: Server | None = None
    restored: bool = False
    strips: str | None = None              # a proxy strips Techo-Mark: from the sync's read ("sync"), or all ("all")


def order(msgs):
    return tuple(sorted(msgs, key=repr))


def add(wire, m):
    return order(wire + (m,))


def remove(wire, m):
    out = list(wire)
    out.remove(m)
    return tuple(out)


class Config(NamedTuple):
    name: str
    seeds: tuple               # Worlds
    script: tuple = ()         # user commands, in order
    peer: tuple = ()           # peer acts, each at most once
    peers: int = 0
    losses: int = 0
    crashes: int = 0
    resends: bool = False      # a timeout while a copy is still out
    depth: int | None = None   # None: to a fixpoint
    resolve: bool = False      # the drain may resolve a review, as a person would (J)
    precise: bool = True       # the seeds agree with the server: with no peer act, nothing may review
    restores: int = 0          # a backup, then `techo restore` from it once (M1r2)


def out_for(w, rid):
    return any(m.rid == rid for m in w.wire)


def dispatches(w):
    """Every dispatch the queue may make now: (label, world)."""
    c = w.client
    room = len(w.wire) < WIRE
    for n, r in c.recs:
        if r.ph == "review" and r.settled:
            # I: a settled review decides nothing; the queue re-checks it, before any other step.
            nr = r._replace(ph="read", head=None, why=None)
            if nr.tb is None and nr.copy is None:
                nr = nr._replace(tb=r.base)
            yield f"recheck {n}", w._replace(client=setrec(c, n, nr))
            continue
        if r.ph != "idle":
            continue
        st, _ = eligible(c, n)
        if st is None:
            continue
        if st.op == "recheck":
            nr = r._replace(ph="read", tb=r.base, head=None, queue=tuple(x for x in r.queue if x is not st))
            yield f"recheck {n}", w._replace(client=setrec(c, n, nr))
            continue
        if not room:
            continue
        c2, q = freeze(c, n, st)
        old = w.old_frozen
        if q.op in ("create", "replace") and c.bulk is not None and c.bulk.old in rec(c2, n).frozen.body[2]:
            old = old | {q.rid}
        yield f"dispatch {n} {st.op}", w._replace(client=c2, wire=add(w.wire, q), old_frozen=old)
    if room and c.suspect is not None and not c.sync_stalled:
        # The sync's own read, due while an answer's mark is unjudged; sent again on its timer, one still out
        # or not (so a read can answer after its resend, or after the stall), until one shows a mark, within
        # its budget: then the sync stalls, for the person to see and resume (S2-C; round 4).
        if c.sync_sends >= SYNC_BUDGET:
            yield "dispatch sync", w._replace(client=c._replace(sync_stalled="unanswered"))
        else:
            yield "dispatch sync", w._replace(client=c._replace(sync_sends=c.sync_sends + 1),
                                              wire=add(w.wire, Req(None, "*", "sync", None, c.sync_round)))
    if c.sync_stalled:
        yield "resume sync", w._replace(client=c._replace(sync_stalled=None, sync_sends=0))
    if room:
        for edge, e in c.edges:
            op = edge_next(c, edge, e)
            if op is not None:
                c2, q = freeze_edge(c, edge, op)
                yield f"dispatch {edge[0]}>{edge[2]} {op}", w._replace(client=c2, wire=add(w.wire, q))
        if bulk_next(c):
            b = c.bulk._replace(out=True, started=True)
            q = Req(None, "*", "rename", None, (b.old, b.new), c.synced)
            yield "dispatch rename", w._replace(client=c._replace(bulk=b), wire=add(w.wire, q))


def gated(w, items, drain=False):
    """While a sync is due a node sends nothing but the sync's read (the M1r2 review, round 4): a dispatch, a
    timer's resend or stall, a resume or an edge's or the tag command's call waits, as a step that changes
    nothing, so no attempt budget is spent and no answer is hidden; the drain takes no such step. After
    the sync decides, the work goes on by itself."""
    if w.client.suspect is None:
        yield from items
        return
    for label, w2 in items:
        sends = any(isinstance(m, Req) and m.op != "sync" for m in (Counter(w2.wire) - Counter(w.wire)).elements())
        if not sends and not label.startswith("stall "):
            yield label, w2
        elif not drain:
            yield label, w


def resends(w, cfg, drain=False):
    """Timeouts: the same request again, with the same ID."""
    c = w.client
    if len(w.wire) >= WIRE:
        return
    for n, r in c.recs:
        if r.ph == "out" and (cfg.resends and not drain or not out_for_node(w, n, r.frozen)):
            if r.sends >= BUDGET:
                yield f"stall {n}", w._replace(client=setrec(c, n, r._replace(ph="stalled")))
            else:
                q = req_of(n, r, r.frozen)
                yield f"recover {n}", w._replace(client=setrec(c, n, r._replace(sends=r.sends + 1)),
                                                 wire=add(w.wire, q))
        if r.ph == "stalled" and c.suspect is not None:
            # The person's resume while a sync is due (round 5): kept, durably; its request waits for the sync
            # and goes on the node's timer once it decides.
            yield f"resume {n}", w._replace(client=setrec(c, n, r._replace(ph="out", sends=0)))
        elif r.ph == "stalled":
            q = req_of(n, r, r.frozen)
            yield f"resume {n}", w._replace(client=setrec(c, n, r._replace(ph="out", sends=1)),
                                            wire=add(w.wire, q))
    for edge, e in c.edges:
        if e.out is not None and not e.kept and (cfg.resends and not drain
                                                  or not any(m.rid == e.out[1] for m in w.wire)):
            q = Req(e.out[1], edge[0], e.out[0], None, (edge[1], edge[2]), c.synced)
            yield f"recover {edge[0]}>{edge[2]}", w._replace(wire=add(w.wire, q))
    b = c.bulk
    if b is not None and b.out and not any(m.op == "rename" for m in w.wire):
        yield "recover rename", w._replace(wire=add(w.wire, Req(None, "*", "rename", None, (b.old, b.new),
                                                                c.synced)))


def out_for_node(w, n, sent):
    if sent.rid is not None:
        return any(m.rid == sent.rid for m in w.wire)
    return any(m.node == n and m.op == sent.step.op for m in w.wire)


def serve(w, m):
    s, a = receive(w.server, m)
    if w.strips == "all" or w.strips == "sync" and m.op == "sync":
        a = a._replace(mark=None)                 # a proxy strips the mark (not covered: S2-C, S3-3)
    return w._replace(server=s, wire=add(remove(w.wire, m), a))


def deliver(w, m):
    r = rec(w.client, m.node) if m.node != "*" else None
    live_ = r is not None and r.ph in ("out", "stalled") and r.frozen is not None and r.frozen.rid == m.rid
    taken = live_ and m.op == "children" and m.status == 200 and r.frozen.step.op == "children"
    if m.op == "sync" or unjudged(w.client, m):
        # The sync's own read, or an answer whose mark the client does not take: the ghosts learn nothing.
        return w._replace(client=orphan_waiters(on_answer(w.client, m)), wire=remove(w.wire, m))
    c = orphan_waiters(on_answer(w.client, m))
    w = w._replace(client=c, wire=remove(w.wire, m))
    if live_ and m.status == 409 and m.code != "request_id_reused" and rec(c, m.node).ph == "refused":
        w = w._replace(refused=w.refused | {(m.node, r.frozen.step)})
    if live_ and r.frozen.step.op == "trash" and (m.status in APPLIED or m.replayed):
        w = w._replace(trashed_at=put(w.trashed_at, m.node, r.frozen.step.seq))
    if taken:
        w = w._replace(swept=put(w.swept, m.node, m.extra))
    if c.bulk is not None and c.bulk.finished and w.fin is None:
        w = w._replace(fin=w.old_frozen)
    return w


def watch(w, n):
    """F: ask the lookup about a watched create's given-up IDs. Found: the node is ours, and the trash
    follows. unknown_request is never final here: no successor's evidence came first."""
    c, s = w.client, w.server
    r = rec(c, n)
    for g in r.given:
        found = lookup(s, g.rid)
        if found is not None and found[1] is not None:
            c = setrec(c, n, r._replace(ph="idle", given=(), queue=()))
            c = adopt(c, n, found[1], g)
            return settle(c, n)
        if found is not None:
            return setrec(c, n, r._replace(ph="dead", given=()))   # made, and purged since
    return c


def read_shows(c, mark):
    """An atomic read's or lookup's answer shows MARK, the database's, read with its data (the guide, "On
    answers"). Not the mark synced to, or none held yet: the answer is set aside, and a sync falls due
    (rule 3). None: it may be used."""
    if mark is None or mark == c.synced:
        return None
    if mark in c.left:
        return c
    return c if c.suspect is not None else c._replace(suspect=mark, sync_round=c.sync_round + 1)


def internal(w, drain=False):
    """Reads, lookups and re-checks: atomic, no wire. While a sync is due, its read goes first: none of these
    is asked; one whose answer shows another mark is set aside, and brings the sync."""
    c = w.client
    if c.suspect is not None:
        return
    aside = read_shows(c, None if w.strips == "all" else w.server.mark)   # the mark the read's answer shows
    if aside is not None:
        # The first read or lookup due, set aside: its answer shows another mark.
        for n, r in c.recs:
            if r.ph in ("read", "look") or r.ph == "watch" and not drain:
                yield f"{'ask' if r.ph == 'watch' else r.ph} {n}", w._replace(client=aside)
                return
        for edge, e in c.edges:
            if e.kept and e.out is not None:
                yield f"lookup {edge[0]}>{edge[2]}", w._replace(client=aside)
                return
        return
    for n, r in c.recs:
        if r.ph == "watch" and not drain:
            c2 = watch(w, n)
            if c2 != c:
                yield f"ask {n}", w._replace(client=orphan_waiters(c2))
    for n, r in c.recs:
        if r.ph in ("read", "look"):
            DECIDED.clear()
            c2 = orphan_waiters(read(w, n) if r.ph == "read" else look(w, n))
            used = DECIDED[-1] if DECIDED else None
            yield f"{r.ph} {n}", w._replace(client=c2, decided=(n, r.base.rev if r.base else None, used))
    for edge, e in c.edges:
        if e.kept and e.out is not None:
            yield f"lookup {edge[0]}>{edge[2]}", w._replace(client=orphan_waiters(ask_edge(w, edge)))


def edges_of(w, cfg):
    """Every event enabled in W: (label, world)."""
    w = w._replace(decided=None)
    c = w.client
    if c.script < len(cfg.script):
        ev = cfg.script[c.script]
        if ev[0] == "resolve":
            c2 = resolve(w, ev[1])
        else:
            c2 = user(c, ev)
        if c2 is not None:
            refused = frozenset(x for x in w.refused if not (ev[0] == "retry" and x[0] == ev[1]))
            yield (f"user {' '.join(map(str, ev[:3]))}",
                   w._replace(client=orphan_waiters(c2)._replace(script=c.script + 1), refused=refused))
    if len(w.peered) < cfg.peers:
        for act in cfg.peer:
            if act not in w.peered:
                s2 = peer(w.server, act)
                if s2 is not None:
                    yield f"peer {' '.join(map(str, act))}", w._replace(server=s2, peered=w.peered + (act,))
    yield from internal(w)
    yield from gated(w, dispatches(w))
    yield from gated(w, resends(w, cfg))
    for m in dict.fromkeys(w.wire):
        if isinstance(m, Req):
            yield f"serve {m.rid or m.op} {m.node}", serve(w, m)
        else:
            yield f"deliver {m.rid or m.op} {m.node} {m.status}", deliver(w, m)
        if w.losses < cfg.losses:
            yield f"lose {m.rid or m.op} {m.node}", w._replace(wire=remove(w.wire, m), losses=w.losses + 1)
    if w.crashes < cfg.crashes and any(isinstance(m, Ans) for m in w.wire):
        wire = tuple(m for m in w.wire if isinstance(m, Req))
        yield "crash", w._replace(wire=wire, crashes=w.crashes + 1)
    if cfg.restores and w.backup is None:
        yield "backup", w._replace(backup=w.server)          # `techo backup`: the data, IDs included
    if cfg.restores and w.backup is not None and not w.restored:
        yield "restore", w._replace(server=restored(w.server, w.backup), restored=True)


# ------------------------------------------------------------------ checks


class Broken(AssertionError):
    pass


def ours(n, rid):
    return rid is not None and rid[:len(n)] == n and rid[len(n):].isdigit()


def oracle_tb(s, n, e, tb):
    """The true base: the write of ours that took E to E + 1, else the base at E."""
    for rid, row in s.ids:
        if row[0] == n and ours(n, rid) and row[2] == (1 if e is None else e + 1) and row[1] not in ("link", "unlink"):
            return get(s.ours, (n, row[2]))
    return None


def restore_check(before, label, after, cfg):
    """The checks once the server was restored (M1r2, restore-mark.md), on every transition: the one
    lineage's checks no longer hold; these do."""
    cb, ca, s = before.client, after.client, after.server
    new = [m for m in (Counter(after.wire) - Counter(before.wire)).elements() if isinstance(m, Ans)]
    for a in new:
        if a.code == "restored" and a.rid is not None and get(s.ids, a.rid) is not None:
            raise Broken("R2: a copy of a write that landed in the database now serving was refused restored")
    if label.startswith("deliver"):
        a = next((Counter(before.wire) - Counter(after.wire)).elements())
        if a.mark is not None and a.mark in cb.left and ca != cb:
            raise Broken("rule 4: an answer from the database the restore replaced settled something")
        took = unsynced(ca, cb) != cb
        # Rule 3: while a sync is due the client does not know which database is serving: no answer but the
        # sync's own read settles anything, whatever mark it shows.
        if a.op != "sync" and cb.suspect is not None and took:
            raise Broken("rule 3: an answer settled something while a sync was due")
        # S1-A (the M1r2 review, round 3): once the client has a sign of the restore (a sync due, or the mark
        # of the database now serving synced to), no request is called landed unless that database holds it.
        if (cb.suspect is not None or cb.synced == s.mark) and took and a.rid is not None \
                and (a.status in APPLIED or a.replayed) and get(s.ids, a.rid) is None:
            raise Broken(f"S1-A: after a sign of the restore, {a.rid} called landed; the database now serving "
                         f"does not hold it")
    if label.startswith("serve") and s.ids != before.server.ids:
        q = next(m for m in (Counter(before.wire) - Counter(after.wire)).elements() if isinstance(m, Req))
        sent = [x for _, r in cb.recs for x in ((r.frozen,) if r.frozen else ()) + r.given if x.rid == q.rid]
        if q.mark is not None and before.server.mark is not None and sent and sent[0].was is not None \
                and live(before.server, q.node) != sent[0].was:
            raise Broken(f"a write of ours that carried the mark landed on a version it never saw: {q}")
    sent = [m for m in (Counter(after.wire) - Counter(before.wire)).elements() if isinstance(m, Req)]
    for q in sent:
        if q.op in ("link", "unlink"):
            e = get(cb.edges, (q.node, q.arg[0], q.arg[1]))
            if e is not None and e.kept:
                raise Broken("rule 5: an edge's held request sent before its lookup settled it")
            continue
        r = rec(cb, q.node) if q.node != "*" else None
        if r is not None and r.held:
            raise Broken(f"rule 5: {q.node}'s held request sent before its lookup settled it")
    for n, ra in ca.recs:
        rb = rec(cb, n)
        if ra.ph == "dead" and (rb is None or rb.ph != "dead") and not purged_anywhere(before, n):
            raise Broken(f"restore: {n} called dead with no purge of it in either database")
        # No step consumed without its request landed in the database now serving, or reviewed: a landing
        # taken under the old mark and still being recovered when the sync comes is held again, never
        # dropped (rule 5). One the client settled before it learned the restore is the guide's limit.
        if rb is not None and ca.synced != cb.synced and cb.synced is not None and recovering(rb) is not None:
            took = recovering(rb)
            if not (ra.held and ra.frozen is not None and took != "?" and ra.frozen.rid == took.rid):
                raise Broken(f"restore: the sync dropped {n}'s landing taken under the old mark")
    if len(after.wire) > WIRE + 1:
        raise Broken("more on the wire than the bound")


def unsynced(c, base):
    """C with the sync's own fields as BASE holds them: what an answer settled, beyond the sync."""
    return c._replace(suspect=base.suspect, synced=base.synced, left=base.left, sync_sends=base.sync_sends,
                      sync_stalled=base.sync_stalled, sync_round=base.sync_round)


def purged_anywhere(w, n):
    """Whether node N was purged in the database now serving, or in the one a restore replaced."""
    return n in w.server.purged or (w.backup is not None and n in w.backup.purged)


def recovering(r):
    """The request whose landing record R is recovering (the give-up rule's read or look, a copy or an effect still to
    take as its true base), or None. From the record's shape, whatever field holds the request."""
    if r.ph not in ("read", "look") or r.held:
        return None
    landing = r.copy is not None or (r.tb is not None and r.base is not None and r.tb.rev != r.base.rev)
    return r.took if landing and r.took is not None else ("?" if landing else None)


def shapes(c):
    """Every record's shape, whatever the lineage (the M1r2 review, round 4): the give-up rule's read decides from a true
    base or a copy, so a record reads with one of them, or with its base to read from."""
    for n, r in c.recs:
        if r.ph == "read" and not r.held and r.base is None and r.tb is None and r.copy is None:
            raise Broken(f"{n} reads with nothing to decide from: no base, no true base, no copy")


def check(before, label, after, cfg):
    """Every transition: the slice's safety properties (a), (c), (d), (e) and 0c's rules."""
    shapes(after.client)
    sent = [m for m in (Counter(after.wire) - Counter(before.wire)).elements() if isinstance(m, Req) and m.op != "sync"]
    if before.client.suspect is not None and after.client.suspect is not None and sent:
        # While a sync is due nothing but its read is sent (round 4); the step whose read decides it may.
        raise Broken(f"{label} sent {sent[0].op} {sent[0].node} while a sync was due")
    if any(m.mark is None for m in sent):
        raise Broken(f"rule 2: {label} sent a write with no mark")
    rekey_check(before, label, after, sent)
    if before.restored or after.restored:
        return restore_check(before, label, after, cfg)
    cb, ca, s = before.client, after.client, after.server
    sent = [m for m in after.wire if isinstance(m, Req) and after.wire.count(m) > before.wire.count(m)]
    first = label.startswith("dispatch")
    for q in sent:
        r = rec(cb, q.node) if q.node != "*" else None
        if q.op in ("link", "unlink"):
            e = get(cb.edges, (q.node, q.arg[0], q.arg[1]))
            for x in (q.node, q.arg[1]):
                if first and not (known(cb, x) and made(before.server, x)):
                    raise Broken(f"(a) {q.op} sent before {x} is known to exist")
                if first and q.op == "link" and rec(cb, x).base.state == "trashed":
                    raise Broken(f"(d) a new link sent to a trashed base {x}")
            if e.out is not None and e.out[1] != q.rid and label.startswith("dispatch"):
                raise Broken("(d) two frozen requests for one edge")
            continue
        if q.op in ("rename", "sync"):
            continue
        if q.rid is not None and any(g.rid == q.rid for g in r.given):
            raise Broken(f"D1: given-up {q.rid} sent again")
        if label.startswith("dispatch") and (r.frozen is not None and r.ph in ("out", "stalled")):
            raise Broken(f"(d) two frozen requests for {q.node}")
        if r.ph == "refused":
            raise Broken(f"H2: {q.node} sent a request while refused")
        if q.op == "create":
            if r.base is not None:
                raise Broken(f"(d) a create of {q.node} sent once it exists")
            parent = q.arg[1]
            if first and parent is not None and not (ready(cb, parent) and made(before.server, parent)):
                raise Broken(f"(a) {q.node}'s create sent before its parent {parent}")
            continue
        if r.base is None:
            raise Broken(f"(d) a write to {q.node} before its create is answered")
        if r.base.state == "trashed" and q.op not in ("untrash", "purge"):
            raise Broken(f"(d) {q.op} sent to {q.node}'s trashed base")
        if first and q.op in ("move", "children") and q.arg is not None \
                and not (ready(cb, q.arg) and made(before.server, q.arg)):
            raise Broken(f"(a) {q.op} of {q.node} sent before {q.arg} is ready")
        if first and q.op == "replace" and r.dep is not None and not (known(cb, r.dep) and made(before.server, r.dep)):
            raise Broken(f"(a) {q.node}'s content sent before {r.dep} exists")
        if q.op == "purge" and label.startswith("dispatch") and q.node in dict(cfg_folders(cfg)) \
                and get(before.swept, q.node) != (0, 0):
            raise Broken(f"(e) {q.node}'s DELETE sent before move-children answered moved 0, left 0")
    for q in sent:
        if first and q.node != "*" and q.op not in ("link", "unlink"):
            st = rec(ca, q.node).frozen.step if rec(ca, q.node).frozen is not None else None
            if (q.node, st) in before.refused:
                raise Broken(f"H2: {q.node}'s refused {st.op} sent again with no retry")
    for n, r in ca.recs:
        rb = rec(cb, n)
        if r.ph == "review" and r.why == "identity" and oracle_tb(s, n, None, None) is not None:
            raise Broken(f"S4: {n} reviewed as not ours, though a create of ours made it")
        if r.base is not None and (rb is None or rb.base is None) and not label.startswith("user resolve") \
                and oracle_tb(s, n, None, None) is None:
            raise Broken(f"S4: {n} taken as ours, though no create of ours made it")
        if r.base is not None and r.ph not in ("dead", "purged"):
            kept = get(s.copies, (n, r.base.rev))
            if kept is not None and (kept.text, kept.mentions, kept.tags) != (r.base.text, r.base.mentions, r.base.tags):
                raise Broken(f"{n}'s base at {r.base.rev} is not what the server kept there")
            for g in r.given:
                if g.e != r.base.rev:
                    raise Broken(f"D2: {n}'s given-up {g.rid} at {g.e}, the base at {r.base.rev}")
            m = live(s, n)
            if m is not None and r.base.rev > m.rev:
                raise Broken(f"{n}'s base is ahead of the server")
        rb = rec(cb, n)
        if rb is not None and rb.base is not None and r.base is not None and r.base.rev < rb.base.rev:
            raise Broken(f"{n}'s base moved back")
        if r.ph == "dead" and n not in s.purged:
            raise Broken(f"{n} dead, but the server holds it")
        if r.ph == "purged" and n not in s.purged:
            raise Broken(f"{n} purged, but the server holds it")
    promote = cfg_promotion(cfg)
    if promote:
        src, task, stripped = promote
        m = live(s, src)
        if m is not None and m.text == stripped and live(s, task) is None:
            raise Broken(f"(c) {src} stripped on the server while {task} does not exist")
    if after.decided is not None:
        check_decision(before, after)
    if len(after.wire) > WIRE + 1:
        raise Broken("more on the wire than the bound")


def rekey_check(before, label, after, sent):
    """M3e0, re-key and keep-local, on every transition. (k) Nothing is sent for a node kept or re-keyed: no
    request on its own routes, and no link frozen with it as the source. (l) Either is given on a Dead node
    alone (D4). (m) Keep-local only marks O kept. A re-key that made no N was refused at the command and
    changes nothing; one that made N made it from O's latest save, kind and parent, and only marks O
    re-keyed to N, its request IDs kept."""
    cb, ca = before.client, after.client
    for q in sent:
        r = rec(cb, q.node) if q.node != "*" else None
        if r is not None and (r.kept or r.rekeyed is not None) \
                and (label.startswith("dispatch") or q.op not in ("link", "unlink")):
            raise Broken(f"(k) {q.op} sent for {q.node}, kept or re-keyed")
    if not label.startswith(("user rekey", "user keep")):
        return
    o = label.split()[2]
    rb, ra = rec(cb, o), rec(ca, o)
    if rb is None or rb.ph != "dead" or ra is None or ra.ph != "dead":
        raise Broken(f"(l) {label} given on {o} in {rb and rb.ph}, or left it in {ra and ra.ph}")
    if label.startswith("user keep"):
        if ra != rb._replace(kept=True):
            raise Broken(f"(m) keep-local changed more of {o} than its mark: {ra}")
        return
    n = label.split()[3]
    rn = rec(ca, n)
    if rn is None:
        # Refused at the command, as a make is (O2): it changes nothing.
        if ra != rb:
            raise Broken(f"(m) a re-key refused at the command changed {o}: {ra}")
        return
    if (rn.kind, rn.save, [(st.op, st.arg) for st in rn.queue]) != (rb.kind, rb.save, [("create", rb.base.parent)]):
        raise Broken(f"(m) {n} is not made from {o}'s latest save, kind and parent: {rn}")
    if ra != rb._replace(rekeyed=n):
        raise Broken(f"(m) the re-key did not mark {o} re-keyed to {n}, or changed more of it: {ra}")


def check_decision(before, after):
    """The rebase, held to the oracle (D): the true base is the write of ours that took the If-Match to
    the next revision, else the base; and each field's three cases."""
    n, e, used = after.decided
    ra = rec(after.client, n)
    if ra is not None and ra.ph == "review" and ra.why == "identity" and rec(before.client, n).base is None:
        if oracle_tb(after.server, n, None, None) is not None:
            raise Broken(f"S4: {n} reviewed as not ours, though a create of ours made it")
    if used is None:
        return
    _, tb, h, queue = used
    if h == "gone":
        return
    landed = oracle_tb(before.server, n, e, None)
    if landed is not None:
        if (tb.rev, tb.state, tb.parent, tb.status, tb.text, tb.mentions) != \
                (landed.rev, landed.state, landed.parent, landed.status, landed.text, landed.mentions):
            raise Broken(f"D6: {n}'s true base {tb} is not the write of ours that landed, {landed}")
    elif e is not None and tb.rev != e:
        raise Broken(f"{n}'s true base names a write of ours that never landed")
    rb = rec(before.client, n)
    if rb.save is not None and (ra.ph != "review" or ra.why == "prose"):
        # The prose (with its id: links) by three values, held independently of the merge's code.
        b, mine, theirs = (tb.text, tb.mentions), rb.save[:2], (h.text, h.mentions)
        both = mine != b and theirs != b and mine != theirs
        if ra.ph == "review" and not both:
            raise Broken(f"{n} reviewed for prose, though only one side changed it")
        if ra.ph != "review" and both:
            raise Broken(f"{n}'s prose changed on both sides and was merged with no review")
        if ra.ph != "review" and ra.save[:2] != (theirs if mine == b else mine):
            raise Broken(f"{n}'s prose after the rebase is neither side's change")
    if ra.ph == "review":
        return
    for f in ("state", "parent", "status"):
        on = [st for st in queue if FIELD.get(st.op) == f]
        kept = [st for st in on if st in ra.queue or (ra.frozen is not None and ra.frozen.step == st)]
        if not on:
            if getattr(ra.base, f) != getattr(h, f):
                raise Broken(f"D: {n}'s {f} with no step of ours is not the head's")
        elif getattr(h, f) == getattr(tb, f):
            if len(kept) != len(on):
                raise Broken(f"D: {n}'s {f} steps dropped though the head did not change it")
        elif getattr(h, f) == project_field(tb, on, f):
            if kept:
                raise Broken(f"D: {n}'s {f} steps kept though the head already has their effect")
        else:
            raise Broken(f"D: {n}'s {f} changed on both sides, and no review")


def cfg_folders(cfg):
    return tuple((ev[1], True) for ev in cfg.script if ev[0] == "folder-purge")


def cfg_promotion(cfg):
    for ev in cfg.script:
        if ev[0] == "promote":
            return ev[1], ev[2], ev[4][0]
    return None


# ---- ends


def node_end(c, n, seen=()):
    """The named end a drained node rests in, or None when it is stranded."""
    r = rec(c, n)
    if r is None:
        return "gone"
    if r.ph in OWN_ENDS:
        if r.ph == "review" and r.settled:
            return None                            # (i): a settled review is re-checked by the queue
        if r.ph == "dead" and (r.rekeyed or r.kept):
            return "re-keyed" if r.rekeyed else "kept"   # Dead still (M3e0), named for the person's choice
        return r.ph
    if r.ph != "idle":
        return None
    st, why = eligible(c, n)
    if st is not None:
        return None
    if why == "done":
        return "done"
    if why == "held":
        return "held"
    # Waiting on another node: it must itself be blocked, visibly, and not lost: a node waiting on one that
    # is gone, Purged, Dead or watched waits for ever, and should have been orphaned.
    if why in seen or lost(c, why):
        return None
    x = rec(c, why)
    if x.base is not None and x.base.state == "trashed":
        return "waiting"
    end = node_end(c, why, seen + (n,))
    return "waiting" if end not in (None, "done") else None


def edge_end(c, edge, e):
    if e.out is not None:
        return None
    if e.want is None or e.want == e.ack or e.ph == "moot":
        return "done"
    if e.ph == "held":
        return "held"
    cond = edge_condition(c, edge, e)
    if cond == "held":
        return "held"
    if cond != "go":
        if lost(c, cond):
            return None                            # its end is gone: it should have been made moot
        end = node_end(c, cond)
        return "waiting" if end not in (None, "done") else None
    return None


def check_end(w, cfg):
    """A drained world: (b), (f), (g), (h), (i), (j)."""
    c, s = w.client, w.server
    if w.wire:
        raise Broken("drained with messages on the wire")
    if c.sync_stalled:
        # The sync stalled where no read shows a mark (a proxy strips it): the end the person sees and resumes.
        if not w.strips:
            raise Broken("the sync stalled with a mark to read")
        return
    for n, r in c.recs:
        end = node_end(c, n)
        if end is None:
            raise Broken(f"(b, j) {n} stranded in {r.ph} {r.why or ''} {eligible(c, n)}")
    for edge, e in c.edges:
        if edge_end(c, edge, e) is None:
            raise Broken(f"(h) edge {edge} stranded: {e}")
    b = c.bulk
    if b is not None and (b.out or b.owed or not b.finished):
        raise Broken("(g) the tag command never finished")
    if w.restored:
        # After a restore the ends above hold; the server's own lineage checks below do not (M1r2).
        for n, r in c.recs:
            if r.held or r.ph in ("read", "look", "out"):
                raise Broken(f"restore: {n} rests with a request held or out")
            if r.ph == "dead" and not purged_anywhere(w, n):
                raise Broken(f"restore: {n} rests dead with no purge of it")
        return
    # M3e0: a re-key's N that rests done holds, on the server, the person's last save of O before the re-key, as
    # the script gave it (not the record's field the code reads), made by one create; unless the person saved N
    # since, or never saved O.
    done = cfg.script[:c.script]
    saved = {ev[1] for ev in done if ev[0] == "save"}
    for o, r in c.recs:
        n = r.rekeyed
        if n is None or n in saved or node_end(c, n) != "done":
            continue
        at = max((i for i, ev in enumerate(done) if ev[:3] == ("rekey", o, n)), default=None)
        latest = [ev[2] for ev in done[:at] if ev[:2] == ("save", o)] if at is not None else []
        if not latest:
            continue
        m = live(s, n)
        if m is None or content(m) != latest[-1] or len([rid for rid, row in s.ids if row[:2] == (n, "create")]) != 1:
            raise Broken(f"(m) {n}, re-keyed from {o}, is done but does not hold the last save of {o}, "
                         f"{latest[-1]}, by one create: {m}")
    cancelled = {ev[1] for ev in cfg.script[:c.script] if ev[0] == "cancel"}
    for n in cancelled:
        r = rec(c, n)
        m = live(s, n)
        if r is None:
            if any(ours(n, rid) for rid, _ in s.ids) or m is not None and get(s.tag_by, n, "").startswith(n):
                raise Broken(f"(f) {n} cancelled and forgotten, though a create of ours made it")
        elif r.ph == "watch":
            pass
        elif m is not None and m.state != "trashed" and r.cancelled and node_end(c, n) == "done":
            raise Broken(f"(f) {n} cancelled, active on the server, and forgotten")
    # (g): no node carries the old tag by a write of ours frozen before the loop finished, unless its ID
    # is one the client gave up and was never told landed: the feed (0h) or a lookup settles that.
    if b is not None and w.fin is not None:
        for n, m in s.nodes:
            maker = get(s.tag_by, n)
            if b.old in m.tags and maker in w.fin:
                r = rec(c, n)
                if r is not None and any(g.rid == maker for g in r.given):
                    STATS["(g) left to the feed: a given-up carrier landed, its answer lost"] += 1
                    continue
                raise Broken(f"(g) {n} carries {b.old} by {maker}, frozen before the loop finished")
    # (e): a child move-children moved ends with that move in its base, and the user's save in a write
    # of ours.
    saves = {ev[1]: ev[2] for ev in cfg.script[:c.script] if ev[0] == "save"}
    for n, moved in s.moved_by:
        r, m = rec(c, n), live(s, n)
        if r is None or m is None or node_end(c, n) != "done":
            continue
        if r.base.rev < moved and r.base.parent != m.parent:
            # A child the client held under the folder must learn its move. One a peer moved in unseen keeps
            # the parent it had, and its revision is the feed's (0h).
            raise Broken(f"(e) {n} was moved by move-children at {moved}; its base still says {r.base.parent}")
        if n in saves and not any(k[0] == n and v.text == saves[n][0] for k, v in s.ours):
            raise Broken(f"(e) {n} done, but its save {saves[n][0]} is not in a write of ours")
    # (h): the server's edge is the desired one where the client has an opinion, unless a late copy of an
    # earlier request of ours, or a peer, changed it after our answer: the feed tells those (0h), and the
    # edge record keeps every ID it sent so that it can.
    for edge, e in c.edges:
        if e.want is None or e.ph in ("moot", "held") or edge_end(c, edge, e) != "done":
            continue
        if not (known(c, edge[0]) and known(c, edge[2])):
            continue
        there = edge in s.edges
        if there != (e.want == "present"):
            maker = get(s.edge_by, edge)
            if maker in e.rids[:-1]:
                STATS["(h) left to the feed: a late copy of an earlier request of ours undid a later one"] += 1
                continue
            if maker == "peer":
                STATS["(h) left to the feed: a peer changed the edge after our answer"] += 1
                continue
            raise Broken(f"(h) edge {edge}: the server has {there}, the client wants {e.want}, by {maker}")
    # ... and a body of ours that is the base has, for each id: link in it, an edge record that wants it.
    for n, r in c.recs:
        m = live(s, n)
        if r.base is None or m is None or node_end(c, n) != "done" or not ours(n, get(s.text_by, n)):
            continue
        if (m.text, m.mentions) != (r.base.text, r.base.mentions):
            continue
        for t in sorted(r.base.mentions):
            e = get(c.edges, (n, "mentions", t))
            if e is None or e.want != "present":
                raise Broken(f"(h) {n}'s write of ours links {t}, and no edge record wants it")
    # ... and an edge Emacs never had an opinion on is touched by no request of ours.
    for edge in s.edges | {k for k, _ in s.edge_by}:
        e = get(c.edges, edge)
        maker = get(s.edge_by, edge, "peer")
        if maker != "peer" and (e is None or maker not in e.rids):
            raise Broken(f"(h) edge {edge} was changed by {maker}, which no edge record sent")
    if cfg.resolve:
        # J: once a person has resolved each review, a child that waited on its parent's is released.
        for n, r in c.recs:
            if r.ph == "review" and r.why != "orphaned":
                raise Broken(f"(j) {n} still in review {r.why} after the person's resolution")
    if cfg.precise and not w.peered:
        # Precision: with no peer, nothing reviews, is refused or dies, and a step is held only when the
        # user queued it after the trash of ours that holds it: no step passed that trash.
        for n, r in c.recs:
            if r.ph in ("review", "refused", "dead", "stopped"):
                raise Broken(f"precision: {n} in {r.ph} {r.why} with no peer act")
            at = get(w.trashed_at, n)
            if at is not None and node_end(c, n) == "held":
                early = [st.op for st in r.queue if st.op in HELD and st.seq < at]
                if early:
                    raise Broken(f"precision: {n}'s {early} queued before its trash, held behind it")


def observe(before, label, after):
    """Count what a transition reached, for the printout."""
    cb, ca = before.client, after.client
    for n, ra in ca.recs:
        rb = rec(cb, n)
        if rb is None:
            continue
        if ra.ph != rb.ph and ra.ph in ("refused", "review", "dead", "purged", "watch", "stalled"):
            STATS[f"{ra.ph} {ra.why or ''}".strip()] += 1
        if label.startswith("deliver") and len(ra.given) < len(rb.given) and ra.ph == "idle" \
                and rb.ph in ("idle", "refused", "watch"):
            STATS["a late applied answer for a given-up ID taken at rest"] += 1
        if label.startswith("deliver") and any(g.landed for g in ra.given) and not any(g.landed for g in rb.given):
            STATS["a given-up ID marked landed while a request is out"] += 1
        if rb.ph == "look" and len(ra.given) < len(rb.given):
            STATS["the give-up rule: a lookup settled a given-up ID"] += 1
        if ra.ph == "review" and ra.settled and not rb.settled:
            STATS["a review learnt a late answer: settled"] += 1
        if label.startswith("recheck"):
            STATS["the queue re-checked a node"] += 1
        if ra.ph == "read" and rb.ph in ("out", "idle", "refused") and (ra.copy is not None or ra.tb is not None) \
                and ra.tb != ra.base:
            STATS["a replay past its revision: " + ("the copy read" if ra.copy is not None else "the effect computed")] += 1
    if after.decided is not None and after.decided[2] is not None:
        n, _, (_, tb, h, queue) = after.decided
        ra = rec(ca, n)
        if h != "gone" and ra is not None and ra.ph == "idle":
            for f in ("state", "parent", "status"):
                on = [st for st in queue if FIELD.get(st.op) == f]
                if on:
                    case = "kept" if getattr(h, f) == getattr(tb, f) else "satisfied"
                    STATS[f"rebase: {f} steps {case}"] += 1
                elif getattr(h, f) != getattr(tb, f):
                    STATS[f"rebase: {f} adopted from the head"] += 1
    # M1r2: what the restore paths reached.
    if ca.synced != cb.synced:
        STATS["after the restore: the mark showed it"] += 1
    for n, ra in ca.recs:
        rb = rec(cb, n)
        if rb is None or not rb.held or ra.held:
            continue
        STATS["after the restore: " + ("sent again as it was" if ra.ph == "out" else
                                       "found: the backup held it" if ra.ph == "read" else
                                       f"lost to the restore: {ra.ph}")] += 1
    for edge, e in ca.edges:
        e0 = get(cb.edges, edge)
        if e0 is not None and e0.kept and not e.kept and label.startswith("lookup"):
            STATS["after the restore: an edge " + ("found" if e.out is None else "sent again")] += 1
    if label.startswith("user keep"):
        STATS["kept here only"] += 1
    if label.startswith("user rekey"):
        n = label.split()[3]
        STATS["re-keyed: " + ("refused at the command" if rec(ca, n) is None else
                              f"the new node's create {'orphaned' if rec(ca, n).ph == 'review' else 'queued'}")] += 1
    b0, b1 = cb.bulk, ca.bulk
    if b1 is not None and b1.owed and not (b0 is not None and b0.owed):
        STATS["a tag command owed the final sweep"] += 1
    for edge, e in ca.edges:
        e0 = get(cb.edges, edge)
        if e.ph != (e0.ph if e0 else "idle") and e.ph in ("held", "moot"):
            STATS[f"an edge {e.ph}"] += 1


def drain_events(w, cfg):
    """The drain: no user command, no peer, no loss. Wire first, then the node's own work."""
    c = w.client
    if w.wire:
        m = w.wire[0]
        return ("serve" if isinstance(m, Req) else "deliver"), (serve(w, m) if isinstance(m, Req) else deliver(w, m))
    if c.sync_stalled and w.strips:
        return None, None   # the mark cannot be read through this proxy: the sync stalls, for the person (S2-C)
    for label, w2 in internal(w, drain=True):
        return label, w2
    for label, w2 in gated(w, dispatches(w), drain=True):
        return label, w2
    for label, w2 in gated(w, resends(w, cfg, drain=True), drain=True):
        return label, w2
    if cfg.resolve:
        for n, r in c.recs:
            if r.ph == "review" and not r.settled and r.why != "orphaned":
                c2 = resolve(w, n)
                if c2 is not None:
                    return f"resolve {n}", w._replace(client=orphan_waiters(c2))
    return None, None


def drain(w, cfg, settled):
    """From W, drain to an end, checking every step; then the end's properties."""
    path = []
    while w not in settled:
        path.append(w)
        if len(path) > DRAIN_BOUND:
            raise Broken(f"drain exceeded {DRAIN_BOUND} steps")
        label, w2 = drain_events(w._replace(decided=None), cfg)
        if label is None:
            check_end(w, cfg)
            for n, _ in w.client.recs:
                # At the sync stalled (a proxy strips its mark) a node rests as it was: the stall is the end.
                ENDS["the sync stalled" if w.client.sync_stalled else node_end(w.client, n)] += 1
            break
        check(w, label, w2, cfg)
        w = w2._replace(decided=None)
    settled.update(path)
    return w


def explore(cfg):
    """Breadth first from the seeds, every event checked, then a drain from every state."""
    seeds = cfg.seeds
    parents = {s: None for s in seeds}
    queue = deque((s, 0) for s in seeds)
    transitions = 0
    STATS.clear()
    ENDS.clear()
    COVER.clear()
    while queue:
        w, level = queue.popleft()
        if cfg.depth is not None and level >= cfg.depth:
            continue
        try:
            steps = list(edges_of(w, cfg))
        except Exception as error:
            # A step the model cannot take (it raised) fails the run as a check does, with its path.
            raise AssertionError(f"{cfg.name}: a step raised {type(error).__name__}: {error}, from: "
                                 f"{' -> '.join(path_to(parents, w))}") from error
        for label, after in steps:
            transitions += 1
            try:
                check(w, label, after, cfg)
            except AssertionError as error:
                raise AssertionError(f"{cfg.name}: {error}, after: {' -> '.join(path_to(parents, w) + [label])}")
            observe(w, label, after)
            after = after._replace(decided=None)
            if after not in parents:
                parents[after] = (w, label)
                queue.append((after, level + 1))
    settled = set()
    for w in parents:
        try:
            drain(w, cfg, settled)
        except Exception as error:
            raise AssertionError(f"{cfg.name}: {type(error).__name__ if not isinstance(error, AssertionError) else ''}"
                                 f"{error}, drained from: {' -> '.join(path_to(parents, w))}") from error
    return len(parents), transitions


def path_to(parents, w):
    path = []
    while parents.get(w) is not None:
        w, label = parents[w]
        path.append(label)
    return list(reversed(path))


# ------------------------------------------------------------------ seeds and explorations


def seed(nodes, script_state=None):
    """A server holding NODES, a client that agrees with it on each."""
    s = Server(nodes=tuple(sorted(nodes.items())))
    c = Client(recs=tuple(sorted((n, Rec(m.kind, base=m, save=content(m))) for n, m in nodes.items())))
    return World(s, c)


def note(rev=1, parent=None, text="n0", tags=(), mentions=(), state="active"):
    return Node("note", rev, state, parent, text, frozenset(mentions), frozenset(tags))


def folder(rev=1, parent=None, kind="project", state="active"):
    return Node(kind, rev, state, parent)


# Two nodes and a parent: a local Project P, a Note C to be made in it, and N, a Note that exists.
TREE = Config(
    "tree: a Project made locally, a child made in it, a Note moved into it, trashed and untrashed",
    seeds=(seed({"N": note()}),),
    script=(("make", "P", "project", None, body("p0"), None), ("make", "C", "note", "P", body("c0"), None),
            ("move", "N", "P"), ("trash", "N"), ("untrash", "N")),
    peer=(("trash", "P"), ("untrash", "P"), ("edit", "N"), ("move", "N", "P"), ("purge", "N")), peers=2,
    losses=1, crashes=1, resends=True)

# A move refused invalid_parent while its parent is trashed, then untrashed: its copy lands late.
LATE_MOVE = Config(
    "late copy: a move refused while its parent is trashed lands once it is untrashed",
    seeds=(seed({"N": note(), "P": folder()}),),
    script=(("move", "N", "P"), ("save", "N", body("n1")), ("retry", "N"), ("untrash", "N")),
    peer=(("trash", "P"), ("untrash", "P"), ("edit", "N"), ("trash", "N")), peers=3, losses=1, resends=True)

# Waiting and holding on the client's own bases, with no peer: a move waiting on a Project still to be made,
# with a save and a trash behind it; a Task made in a folder the user then trashes, with a command behind it
# (a create into a folder already in the trash is refused at the command, O2); a folder's purge whose
# children's target the user trashed; then untrash.
WAITS = Config(
    "waits: steps waiting on a parent not yet made or trashed by the user, steps behind them, and untrash",
    seeds=(seed({"N": note(), "G": folder(), "F": folder(parent="G"), "C": note(parent="F")}),),
    script=(("make", "P", "project", None, body("p0"), None), ("move", "N", "P"), ("save", "N", body("n1")),
            ("trash", "N"), ("make", "T", "task", "G", body("t0"), "TODO"), ("trash", "G"), ("done", "T"),
            ("folder-purge", "F"), ("untrash", "G")),
    losses=1)

# A create and a move queued into F, then F purged as a folder, twice: refused at the command while either
# waits on F, accepted once both are answered; then its loop moves them out.
DEPENDED = Config(
    "depended on: a create and a move into a folder, then the folder purged while they wait, and after",
    seeds=(seed({"G": folder(), "F": folder(parent="G"), "N": note()}),),
    script=(("make", "C", "note", "F", body("c0"), None), ("move", "N", "F"), ("folder-purge", "F"),
            ("folder-purge", "F")),
    losses=1)

# The parent purged elsewhere: C made in P and N moved into P, then P put in our trash, so each waits on it
# (a create or a move into a folder already in the trash is refused at the command, O2); a peer purges P;
# our untrash finds it gone, and each waiter is orphaned; the user cancels both.
ORPHANS = Config(
    "orphans: steps waiting on a parent a peer purges, orphaned, then cancelled",
    seeds=(seed({"P": folder(), "N": note()}),),
    script=(("make", "C", "note", "P", body("c0"), None), ("move", "N", "P"), ("trash", "P"), ("untrash", "P"),
            ("cancel", "C"), ("cancel", "N")),
    peer=(("purge", "P"),), peers=1, losses=1)

# A move into P while a peer moves P under the moved node (a loop) and trashes it: the build answers
# invalid_parent, a loop-first server would_loop; the client takes any 409 alike.
LOOP = Config(
    "loop: a move into a parent a peer moves under it and trashes",
    seeds=(seed({"A": folder(), "P": folder()}),),
    script=(("move", "A", "P"), ("retry", "A")),
    peer=(("move", "P", "A"), ("trash", "P"), ("untrash", "P"), ("move", "P", None)), peers=3, losses=1,
    resends=True)

STRIPPED = "s1"
# Promotion: the Task's create, then the Note's stripped save; Task commands; the Task's parent may be trashed.
TASKS = Config(
    "promotion and Task commands: the Note waits for its Task; done, reopen; peer status changes",
    seeds=(seed({"S": note(text="s0"), "Q": folder()}),),
    script=(("promote", "S", "T", "Q", body(STRIPPED, mentions=("T",)), body("t0")), ("done", "T"),
            ("reopen", "T"), ("retry", "T")),
    peer=(("trash", "Q"), ("untrash", "Q"), ("done", "T"), ("edit", "S")), peers=2, losses=1, crashes=1,
    resends=True)

# A folder purge: trash, move-children to the folder's parent until moved is 0, then DELETE.
FOLDER = Config(
    "folder purge: move-children until moved is 0, trash, DELETE; a child trashed, one arriving late, the folder untrashed",
    seeds=(seed({"F": folder(), "C1": note(parent="F", text="a0"), "C2": note(parent="F", text="b0"), "X": note()}),),
    script=(("folder-purge", "F"), ("save", "C1", body("a1")), ("resolve", "F")),
    peer=(("trash", "C2"), ("untrash", "F"), ("move", "X", "F")), peers=2, losses=1)

# Links: mentions born from our writes; a related edge from a property; peers link, unlink and trash.
LINKS = Config(
    "links: mentions born from our writes, a related edge, the ends made and trashed",
    seeds=(seed({"A": note(text="a0")}),),
    script=(("make", "B", "note", None, body("b0"), None), ("save", "A", body("a1", mentions=("B",))),
            ("relate", "B", "A", "present"), ("save", "A", body("a2"))),
    peer=(("link", "A", "mentions", "B"), ("unlink", "A", "mentions", "B"), ("trash", "B"), ("untrash", "B")),
    peers=2, losses=1, resends=True)

# A bulk rename queued behind an offline create carrying the old tag, whose parent may be trashed.
BULK = Config(
    "bulk rename: an offline create carrying the old tag, refused, retried, landing late",
    seeds=(seed({"Q": folder(), "Y": note(tags=("old",))}),),
    script=(("make", "X", "note", "Q", body("x0", tags=("old",)), None), ("rename", "old", "new"),
            ("save", "Y", body("y1", tags=("old",))), ("retry", "X")),
    peer=(("trash", "Q"), ("untrash", "Q")), peers=2, losses=1, crashes=1, resends=True)

# Cancel: a create never sent, one with a copy out, one refused with its copy still on its way.
CANCEL = Config(
    "cancel: a create never sent, maybe landed, refused and watched",
    seeds=(seed({"Q": folder()}),),
    script=(("make", "X", "note", "Q", body("x0"), None), ("cancel", "X")),
    peer=(("trash", "Q"), ("untrash", "Q")), peers=2, losses=1, crashes=1, resends=True)


# M3b1: a save and a cancel in every state a node meets, so the queue table has a row for each. N is moved
# into P, saved, retried, saved, cancelled and moved into Q; a peer trashes P (the move refused), untrashes
# it (the refused copy lands late) and edits N (a 412, read and looked up). A cancel while N is read or looked
# up after a 412 is refused before the table (the shell's words), so the script waits there.
EVERYWHERE = Config(
    "everywhere: a save and a cancel in every state a moved node meets",
    seeds=(seed({"N": note(), "P": folder(), "Q": folder()}),),
    script=(("move", "N", "P"), ("save", "N", body("n1")), ("retry", "N"), ("save", "N", body("n2")),
            ("cancel", "N"), ("move", "N", "Q")),
    peer=(("trash", "P"), ("untrash", "P"), ("edit", "N")), peers=3, losses=1, crashes=1, resends=True)

# M3b1: an orphaned create that sent before. C, a Project, is made in P, and D, a Note, in C; C is refused while
# a peer has P in the trash, and retried; the peer purges P and our save of P learns it (404): C, waiting on P, is
# orphaned holding its given-up ID. Cancelled, it is watched (F), and D, waiting on it, orphaned; then a command
# on C is refused and a save of it is kept. Last, E is made in P and N moved into it, P lost: each orphaned at once.
ORPHAN_SENT = Config(
    "orphan that sent: a create refused, retried, orphaned by a peer's purge, cancelled, then commanded and saved",
    seeds=(seed({"P": folder(), "N": note()}),),
    script=(("make", "C", "project", "P", body("c0"), None), ("make", "D", "note", "C", body("d0"), None),
            ("save", "P", body("p1")), ("retry", "C"), ("cancel", "C"), ("archive", "C"), ("save", "C", body("c1")),
            ("make", "E", "note", "P", body("e0"), None), ("move", "N", "P")),
    peer=(("trash", "P"), ("purge", "P")), peers=2, losses=1)


# M3e0: re-key and keep-local. O, alone or in a Project P, saved while a peer trashes and purges it: its save's
# 404 makes it Dead; the person keeps it here only, saves it again (taken, sent nowhere), then re-keys it as N.
# No restore (O back after one is not modelled: incoming.md), and N's parent is not lost here (a named spec
# holds that).
REKEY = Config(
    "re-key: a Note purged elsewhere with its save unsent, kept here only, saved, then re-keyed; alone or in a Project",
    seeds=(seed({"O": note()}), seed({"P": folder(), "O": note(parent="P")})),
    script=(("save", "O", body("o1")), ("keep", "O"), ("save", "O", body("o2")), ("rekey", "O", "N")),
    peer=(("trash", "O"), ("purge", "O")), peers=2, losses=1, crashes=1, resends=True)


def review_seeds():
    """I and J: a review unresolved (0c's uncovered fallback, abstracted) whose request's late answer is on
    its way; and a parent's create in such a review, with a child waiting on it."""
    out = []
    # N's replace landed at 2 uncovered; its answer is late; a peer wrote after it.
    w = seed({"N": note()})
    sent = Sent("N1", Step("replace"), 1, body("n1"))
    s = w.server
    s, a = receive(s, req_of("N", rec(w.client, "N"), sent))
    s = peer(s, ("edit", "N"))
    r = rec(w.client, "N")._replace(ph="review", why="unresolved", frozen=sent, save=body("n1"), k=1)
    out.append(World(s, setrec(w.client, "N", r), wire=(a,)))
    # P's create landed uncovered; its 201 lost; the review waits for a person; C waits on P.
    w = seed({})
    c = user(w.client, ("make", "P", "project", None, body("p0"), None))
    c = user(c, ("make", "C", "note", "P", body("c0"), None))
    p = rec(c, "P")
    sent = Sent("P1", p.queue[0], None, body("p0"))
    s, a = receive(w.server, req_of("P", p, sent))
    c = setrec(c, "P", p._replace(ph="review", why="unresolved", frozen=sent, queue=(), k=1))
    out.append(World(s, c, wire=(a,)))
    out.append(World(s, c))
    return tuple(out)


REVIEWS = Config(
    "reviews: a settled review re-checked by the queue; a child waiting on its parent's review",
    seeds=review_seeds(), script=(("resolve", "P"),), peer=(("edit", "N"), ("trash", "P")), peers=1,
    losses=1, resolve=True, precise=False)


# M1r2: a backup, then `techo restore`: a Project made, a Note replaced and moved into it, related to it; a
# peer edits the Note; a loss. Every request carries the mark; after the restore each is held back, looked
# up, sent again on the node as it was or decided as after a 412; the edge's sent again.
RESTORED = Config(
    "restore: a backup and `techo restore`; a Project made, a Note replaced and moved into it, related to it",
    seeds=(seed({"N": note()}),),
    script=(("make", "P", "project", None, body("p0"), None), ("save", "N", body("n1")), ("move", "N", "P"),
            ("relate", "N", "P", "present")),
    peer=(("edit", "N"),), peers=1, losses=1, resends=True, restores=1, precise=False)

# The M1r2 review's case: a move refused (its parent trashed), retried, refused again by a peer's edit, so
# the give-up rule reads the head and looks up the given-up ID; the restore undoes the edit and the trash; B's answer
# brings the sync; a peer's tag after the restore uses A's revision again. Three peer acts, either side.
RESTORED_LOOK = Config(
    "restore: a move refused and retried, the give-up rule's read and look across a restore, three peer acts",
    seeds=(seed({"A": note(), "P": folder(), "B": note()}),),
    script=(("move", "A", "P"), ("retry", "A"), ("save", "B", body("b1"))),
    peer=(("trash", "P"), ("edit", "A"), ("tag", "A", "t")), peers=3, losses=1, restores=1, precise=False)


# Round 3 (S2-C, S3-3): a proxy strips Techo-Mark from the sync's read only, or from every answer, after the
# client learnt a mark. A save out across a restore, a loss: the sync's reads show no mark, the sync stalls,
# visibly, with nothing settled meanwhile; the drain ends there.
STRIPPED = Config(
    "a proxy that strips the mark from the sync's read, or from every answer, across a restore",
    seeds=(seed({"N": note()})._replace(strips="sync"), seed({"N": note()})._replace(strips="all")),
    script=(("save", "N", body("n1")),), losses=1, resends=True, restores=1, precise=False)


# Round 4 of the M1r2 review: the give-up rule's recovery of a create across a restore. A create refused once (409, its
# folder trashed by a peer), its ID given up and still unsettled, retried after the folder is untrashed; its
# retry's 412 (the given-up copy landed) sends it to the give-up rule's look; B's answer brings the sync. Two peer acts,
# a resend; the backup may be taken before the first landing or after it.
RESTORED_CREATE = Config(
    "restore: a create refused, retried, in the give-up rule's look across a restore, two peer acts",
    seeds=(seed({"F": folder(), "B": note()}),),
    script=(("make", "P", "note", "F", body("p0"), None), ("retry", "P"), ("save", "B", body("b1"))),
    peer=(("trash", "F"), ("untrash", "F")), peers=2, crashes=1, resends=True, restores=1, precise=False)


# Round 4: the give-up rule's recovery of every other kind of step across a restore, one run each. A step with an If-Match
# a peer's act outdates is answered 412: the give-up rule reads the head (its read) and decides; the restore can come at
# any point, the backup before or after our write lands. A replace, a lifecycle command, a Task command. The
# move's refusal, given-up ID and look are RESTORED_LOOK's; the create's are RESTORED_CREATE's.
def restored_kind(name, nodes, script, peer):
    return Config(f"restore, the give-up rule across it: {name}", seeds=(seed(nodes),), script=script, peer=peer,
                  peers=len(peer), losses=1, crashes=1, resends=True, restores=1, precise=False)


TASK_NODE = Node("task", 1, "active", None, "t0", status="TODO")
RESTORED_KINDS = (
    restored_kind("a create whose answers are lost", {"F": folder()}, (("make", "P", "note", "F", body("p0"), None),),
                  ()),
    restored_kind("a replace a peer's edit outdates", {"A": note()}, (("save", "A", body("a1")),),
                  (("edit", "A"),)),
    restored_kind("a move a peer's edit outdates", {"A": note(), "P": folder()}, (("move", "A", "P"),),
                  (("edit", "A"),)),
    restored_kind("an archive a peer's edit outdates", {"A": note()}, (("archive", "A"),), (("edit", "A"),)),
    restored_kind("a Task's done a peer's edit outdates", {"T": TASK_NODE}, (("done", "T"),), (("edit", "T"),)),
)
# Every (phase, kind of step) a sync's restore must meet in the restore runs together (COVER, printed as a
# table): each kind of step queued, out, stalled and in the give-up rule's read; the kinds a 409 can refuse with the
# revision unchanged (a create, a move: their parent or target) refused, given up, and in the give-up rule's look; a
# create's landing taken in its read. A cell none of the runs reaches fails them.
COVER_REQUIRED = frozenset(
    [(ph, k) for k in ("create", "replace", "move", "archive", "done") for ph in ("idle", "out", "read")]
    + [(ph, k) for k in ("create", "move") for ph in ("refused", "look")]
    + [("stalled", k) for k in ("create", "replace", "move", "archive", "done")])


def against(cfg, *quirks):
    """CFG against a server that behaves, where the guide is silent, the other way from this build."""
    seeds = tuple(w._replace(server=w.server._replace(quirks=frozenset(quirks))) for w in cfg.seeds)
    return cfg._replace(name=f"{cfg.name.split(':')[0]}, against a server with {', '.join(quirks)}", seeds=seeds)


# M3e3: the production steps that can meet a node purged under them are a move and a Task command, which run on
# the queue table (operations.md, "Re-key and keep-local"). T's done races a peer's edit (a 412, or a replay past
# its revision: the copy read), trash (held, or refused wrong_state) and purge (a 404, or a replay of a purged
# node: Dead), under a loss, a crash and slow links.
TASK_RACE = Config(
    "a Task command racing a peer's edit, trash and purge, one loss, one crash, resends",
    seeds=(seed({"T": TASK_NODE}),),
    script=(("done", "T"),),
    peer=(("edit", "T"), ("trash", "T"), ("purge", "T")), peers=3, losses=1, crashes=1, resends=True)

# Every exploration is walked by the trace export: the tables' evidence (machines.md). Re-key's two events are
# not tabled (D3: the trace export passes over them, its QUEUE_UNTABLED); its steps before and after
# them are, and since M3e3 its run is walked with the others, so the keys its save racing a peer's purge meets
# have rows (M3e0 found nine no other run met).
EXPLORATIONS = (TREE, LATE_MOVE, WAITS, DEPENDED, ORPHANS, LOOP, TASKS, FOLDER, LINKS, BULK, CANCEL, REVIEWS,
                against(LOOP, "loop-first"), against(WAITS, "no-trashed-children"),
                against(LINKS, "link-state-first"), RESTORED, RESTORED_LOOK, STRIPPED, RESTORED_CREATE) + RESTORED_KINDS \
    + (EVERYWHERE, ORPHAN_SENT, REKEY, TASK_RACE)


def counts(counter):
    return ", ".join(f"{n:,} {what}" for what, n in sorted(counter.items())) or "none"


def main():
    print(f"Bounds: a request is sent only while fewer than {WIRE} messages are on the wire; {BUDGET} sends of one "
          f"frozen request between resumes; move-children moves {CHILD_CAP} child a call, a tag command changes "
          f"{TAG_CAP} node a call; every state drained to a named end within {DRAIN_BOUND} steps, each step checked.")
    covered = Counter()
    for cfg in EXPLORATIONS:
        states, transitions = explore(cfg)
        covered += COVER
        print(f"{cfg.name[0].upper() + cfg.name[1:]}: {states:,} distinct states, {transitions:,} transitions; "
              f"all checks passed.")
        print(f"  Reached: {counts(STATS)}.")
        print(f"  Drained nodes rest in: {counts(ENDS)}.")
    coverage(covered)


def coverage(covered):
    """The (phase, kind of step) of every record a sync's restore met, over every restore run, as a table;
    a required cell (COVER_REQUIRED) none reached fails the run (the M1r2 review, round 4)."""
    print("A restore's sync met records in, over every restore run (phase, kind of step, transitions):")
    for (ph, kind), n in sorted(covered.items()):
        print(f"  | {ph} | {kind} | {n:,} |{'' if (ph, kind) in COVER_REQUIRED else ' (not required)'}")
    missing = sorted(cell for cell in COVER_REQUIRED if not covered[cell])
    assert not missing, f"cells a sync can meet that no restore run reached: {missing}"
    print(f"Every one of the {len(COVER_REQUIRED)} required cells reached.")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are enabled.")
    main()
