"""Offline Note creation model. Run with Python 3.10+ from any directory.

Slice 0c: definite refusals, revision 1 as the true merge base after a lost
201, lifecycle and parent in the adopted version, a trusted 201, agreement on
the fields sent, an attempt budget over every request, faulted reads, 401,
an apply step, and an oracle that knows whether our create made the node.
"""

from collections import Counter, deque
from dataclasses import dataclass, replace
from pathlib import Path
from runpy import run_path
from typing import NamedTuple
from tag_model import UNVERIFIED, Content, Review, effective_tags, preview, reconcile, same_raw, server_tags


NOTE_ID = "019ae000-0000-7000-8000-000000000001"
PROJECT_ID = "019ae000-0000-7000-8000-000000000002"
FOLDER = "019ae000-0000-7000-8000-0000000000f0"  # where a peer moves the node
EMOJI = ("❤️",)   # U+2764 U+FE0F: a tag the server refuses (400)
HUGE = "huge"    # stands for a body over 1 MiB (413)

REFUSED = ("400", "409", "413")  # the create was not applied: retire it
RETRY = "503"                    # not applied: send the frozen create again
UNKNOWN = ("500", "504")         # may have committed: send it again, and a 412 says so
FAULTS = ("503", "500", "504")   # a read that failed: read again
ATTEMPT_BUDGET = 4               # requests for one frozen create before it stalls
WIRE = 2                         # requests on the wire, at most, when sending one
DEFAULTS = {"task": (("status", "TODO"),)}  # props a create answer fills in


@dataclass(frozen=True)
class Payload:
    body: str = "A"
    title: str = "Studio"
    parent: str | None = None
    kind: str = "note"
    content_type: str = "text/org"  # sent, and constant in this model
    props: tuple = ()  # Canonical members for semantic comparison.
    tags: tuple | None = ()


@dataclass(frozen=True)
class Node:
    payload: Payload
    revision: int = 1
    state: str = "active"


@dataclass(frozen=True)
class Message:
    kind: str
    token: int
    uid: str
    data: Payload | Node | None = None


class Doc(NamedTuple):
    """What a merge decides: the prose, the tags and the title."""
    text: str
    tags: tuple | None
    title: str


def doc(payload):
    return Doc(payload.body, payload.tags, payload.title)


def scalar(base, local, remote):
    """Three-way merge of one value; None when both sides changed it differently."""
    if local == base:
        return remote
    if remote == base or local == remote:
        return local
    return None


def merge(base, local, remote, ack=None):
    """Prose and tags by tag_model.reconcile; the title as one scalar. An
    unchanged remote merges to the local save, provable tags or not."""
    if (remote.text, remote.tags, remote.title) == (base.text, base.tags, base.title):
        return Doc(local.text, effective_tags(local.tags, base.tags, ack), local.title)
    body = reconcile(Content(base.text, base.tags), Content(local.text, local.tags),
                     Content(remote.text, remote.tags), ack)
    if isinstance(body, Review):
        return body
    title = scalar(base.title, local.title, remote.title)
    return Review("title") if title is None else Doc(body.text, body.tags, title)


def preview_props(kind, props):
    """The client's preview of the stored form: the defaults it knows filled in."""
    return tuple(sorted({**dict(DEFAULTS.get(kind, ())), **dict(props)}.items()))


@dataclass(frozen=True)
class Client:
    phase: str = "empty"
    uid: str | None = None
    local: Payload | None = None
    frozen: Payload | None = None      # kept in merging, review and handoff as their record
    base: Node | None = None           # established: the agreed base; else the true base
    detail: str | Node | None = None   # the observed head, or why the ID is dead
    serial: int = 0
    live: int | None = None
    tag_ack: tuple | None = None
    sends: int = 0                     # requests for the frozen create, for the budget
    refused: Payload | None = None     # the retired create a new save must differ from
    error: str | None = None           # durable: the last refusal, until the next freeze
    result: Doc | Review | str | None = None  # the merge, the review, or why it stalled
    doubtful: tuple = ()               # per ID: creates sent that may still make the node
    taken: bool = False                # per ID: a 412 showed it in use
    candidate: Node | None = None      # revision 1, if it is ours: ours cannot be proved

    @property
    def unresolved(self):
        return bool(self.doubtful)

    def holds(self, payload):
        return (replace(self.local, tags=None) == replace(payload, tags=None)
                and same_raw(self.local.tags, payload.tags))

    def after_save(self):
        """A refusal blocks only its own content: a save that differs frees the Note."""
        if self.phase == "refused" and not self.holds(self.refused):
            return replace(self, phase="queued", refused=None)
        return self

    def same_meta(self, payload, sent=None):
        """The fields sent that no merge covers: kind, content type, props."""
        f = sent or self.frozen
        return ((payload.kind, payload.content_type) == (f.kind, f.content_type)
                and preview_props(f.kind, f.props) == payload.props)

    def doubt(self, payload):
        """Remember a create sent whose outcome is unknown."""
        return self.doubtful if payload in self.doubtful else self.doubtful + (payload,)

    def issue(self):
        if self.frozen is not None and self.sends >= ATTEMPT_BUDGET:
            return replace(self, phase="stalled", result="budget"), None
        token = self.serial + 1
        sends = self.sends + 1 if self.frozen else 1
        if self.phase in ("checking", "probing"):
            kind = "get" if self.phase == "checking" else "getrev"
            return replace(self, serial=token, live=token, sends=sends), Message(kind, token, self.uid)
        frozen = self.frozen or self.local
        error = self.error if self.frozen else None
        client = replace(self, phase="creating", frozen=frozen, serial=token, live=token,
                         sends=sends, error=error, result=None)
        return client, Message("create", token, self.uid, frozen)

    def restart(self):
        """Timeout or restart: a frozen create may have a send out that the state does not show."""
        doubtful = self.doubt(self.frozen) if self.frozen is not None else self.doubtful
        return replace(self, live=None, doubtful=doubtful)

    def resume(self):
        """Once the ID is known in use, read it; else send the frozen create."""
        return replace(self, phase="checking" if self.taken else "creating", sends=0, result=None)

    def proven(self, **changes):
        """A read or a 201 proved what our creates did: none can still land."""
        return replace(self, doubtful=(), **changes)

    def receive(self, msg):
        if msg.token != self.live or msg.uid != self.uid:
            return self
        c = replace(self, live=None)
        if msg.kind == "401":
            # Not applied. Authentication is slice 0f.
            return replace(c, phase="stalled", result="401")
        if c.phase != "creating" and msg.kind in FAULTS:
            return c  # a read failed: the next dispatch reads again
        if msg.kind == "412":
            return replace(c, phase="checking", taken=True)
        if msg.kind in REFUSED:
            return c.refuse(msg.kind)
        if msg.kind == RETRY or msg.kind in UNKNOWN:
            # Still creating: the next dispatch sends the frozen create again. A 500
            # or 504 may have made the node.
            return replace(c, doubtful=c.doubt(c.frozen) if msg.kind in UNKNOWN else c.doubtful)
        if msg.kind == "404" and not c.taken:
            return replace(c, phase="creating")  # never shown in use: the ID is free
        if msg.kind in ("404", "norev"):
            # Occupied and unreadable: another account's ID, or purged. The ID is
            # dead for everyone; slice 0h re-keys the Note.
            return c.proven(phase="handoff", detail="404")
        if msg.kind == "rev":
            return c.settle(msg.data)
        node = msg.data
        if msg.kind == "read" and not c.doubtful:
            # Every create we sent was answered "not applied": the node is not ours.
            return c.proven(phase="review", detail=node, result=Review("identity"))
        tags = preview(c.frozen.tags or ())
        agrees = msg.kind == "201" or (c.same_meta(node.payload) and node.payload.body == c.frozen.body
                                       and node.payload.title == c.frozen.title
                                       and tags == node.payload.tags)
        # Only revision 1 can be our create; past it, revision 1 says whose node it is.
        settles = msg.kind == "201" or node.revision == 1
        if agrees and settles and (node.state, node.payload.parent) == ("active", c.frozen.parent):
            ack = ((c.frozen.tags, node.payload.tags)
                   if same_raw(c.local.tags, c.frozen.tags) and c.frozen.tags is not None
                   and c.frozen.tags != node.payload.tags else None)
            return c.proven(phase="established", base=node, frozen=None, sends=0, tag_ack=ack)
        if node.revision == 1:
            # Revision 1 shows everything a create sends, the parent included.
            return replace(c, detail=node).settle(node, head=True)
        return replace(c, phase="probing", detail=node)  # did revision 1 hold our create?

    def refuse(self, code):
        held = self.holds(self.frozen)
        return replace(self, phase="refused" if held else "queued", frozen=None, sends=0,
                       refused=self.frozen if held else None, error=code)

    def settle(self, first, head=False):
        """Revision 1, as a copy (no parent) or as the head itself: did one of
        our creates make it? Compared with every create we sent that may have."""
        node, f = self.detail, self.frozen
        sent = (f,) + tuple(p for p in self.doubtful if p != f)

        def fields(p):  # everything a create sends but the tags
            return (self.same_meta(first.payload, p) and (first.payload.body, first.payload.title) == (p.body, p.title)
                    and (not head or first.payload.parent == p.parent))
        mine = [p for p in sent if fields(p) and preview(p.tags or ()) == first.payload.tags]
        maybe = [p for p in sent if fields(p) and preview(p.tags or ()) == UNVERIFIED]
        p = (mine or maybe or [None])[0]
        if p is None:
            return self.proven(phase="review", result=Review("identity"))
        # Revision 1 as that create made it: active, under its parent.
        base = p and replace(first, state="active", payload=replace(first.payload, parent=p.parent))
        known = dict(base=base) if mine else dict(candidate=base)
        if (node.state, node.payload.parent) != ("active", f.parent):
            return self.proven(phase="handoff", **known)
        if not mine:
            # Ours or not cannot be proved; "not ours" gives no merge, so it is a review.
            return self.proven(phase="review", candidate=base, result=Review("unavailable"))
        if not self.same_meta(node.payload):
            return self.proven(phase="review", base=base, result=Review("fields"))
        return self.proven().decide(base, node)

    def decide(self, base, head):
        merged = merge(doc(base.payload), doc(self.local), doc(head.payload), self.tag_ack)
        if isinstance(merged, Review):
            return replace(self, phase="review", base=base, result=merged)
        kept = Doc(self.local.body, effective_tags(self.local.tags, head.payload.tags, self.tag_ack),
                   self.local.title)
        if merged == kept:
            return replace(self, phase="established", base=head, frozen=None, sends=0, detail=None)
        return replace(self, phase="merging", base=base, sends=0, result=merged)

    def apply(self):
        """Write the merge into the file and take the head as the base. A save
        since Decide is merged again against the recorded true base and head."""
        head = self.detail
        merged = merge(doc(self.base.payload), doc(self.local), doc(head.payload), self.tag_ack)
        if isinstance(merged, Review):
            return replace(self, phase="review", result=merged)
        tags = None if self.local.tags is None else merged.tags
        local = replace(self.local, body=merged.text, title=merged.title, tags=tags)
        return replace(self, phase="established", local=local, base=head, detail=None, result=None,
                       tag_ack=None, frozen=None)


def stored_props(kind, props):
    """The server's stored form, answered with the kind's defaults filled in."""
    members = dict(DEFAULTS.get(kind, ()))
    members.update(props)
    return tuple(sorted(members.items()))


@dataclass(frozen=True)
class Server:
    node: Node | None = None
    reserved: bool = False  # Other account or purged ID.
    parent_valid: bool = True
    older: tuple = ()        # earlier revisions, oldest first
    bare: frozenset = frozenset()  # revisions that kept no copy

    def stored(self, n):
        """Ground truth: the node as it stood at revision n."""
        found = [v for v in self.older + (self.node,) if v.revision == n]
        return found[0] if found else None

    def revision(self, n):
        """A kept copy, as /revisions/{n} answers it: no state, no parent."""
        v = self.stored(n)
        if v is None or n in self.bare:
            return None
        return Node(replace(v.payload, parent=None), v.revision)

    def handle(self, msg, fault=None):
        """The key first (401); body checks (400, 413) before the job; in it,
        412, then the parent (409)."""
        assert msg.uid == NOTE_ID
        if fault in ("401", "503", "500") or (fault == "504" and msg.kind != "create"):
            return self, replace(msg, kind=fault, data=None)
        gone = self.reserved or self.node is None
        if msg.kind == "get":
            kind = "404" if gone else "read"
            return self, replace(msg, kind=kind, data=None if gone else self.node)
        if msg.kind == "getrev":
            first = None if gone else self.revision(1)
            return self, replace(msg, kind="rev" if first else "norev", data=first)
        assert msg.kind == "create"  # PUT with If-None-Match: *
        if msg.data.tags is not None and EMOJI[0] in msg.data.tags:
            return self, replace(msg, kind="400", data=None)
        if msg.data.body == HUGE:
            return self, replace(msg, kind="413", data=None)
        if self.node or self.reserved:
            return self, replace(msg, kind="412", data=None)
        if msg.data.parent and not self.parent_valid:
            return self, replace(msg, kind="409", data=None)
        node = Node(replace(msg.data, tags=server_tags(msg.data.tags)))
        node = replace(node, payload=replace(node.payload, props=stored_props(msg.data.kind, msg.data.props)))
        return replace(self, node=node), replace(msg, kind="504" if fault == "504" else "201", data=node)


@dataclass(frozen=True)
class Bounds:
    peers: int = 1          # peer actions on the server
    faults: bool = True     # 401, 503, 500 and 504 answers to any request
    refusable: bool = True  # local saves the server refuses: EMOJI (400), HUGE (413)
    edits: bool = True      # local saves at all


FULL = Bounds()
DRAIN = Bounds(peers=0, faults=False, refusable=False, edits=False)


@dataclass(frozen=True)
class World:
    client: Client = Client()
    server: Server = Server()
    online: bool = False
    parent_known: bool = False
    wire: tuple = ()
    peers: int = 0
    # Ghosts, from the wire and the world's events alone, never from the client's fields.
    sent: tuple = ()           # every frozen create sent, in order
    landed: bool = False       # our create made the node
    spent: int = 0             # requests since the frozen create's first send or a resume
    doubt: frozenset = frozenset()  # (token, create) sent that no "not applied" answer settled
    live: frozenset = frozenset()   # tokens sent since the last restart: their answers are delivered
    restarted: bool = False    # a restart after a create went out, for this ID
    taken: bool = False        # a 412 was delivered: the ID is in use

    @property
    def unsure(self):
        """Whether a create we sent may still make the node, as far as the
        client can know: one is unsettled, or a restart lost what it knew."""
        return self.restarted or bool(self.doubt)


# Capture at the top level or under a Project; the last omits the tags property.
CAPTURES = (("capture", None, ()), ("capture child", PROJECT_ID, ()), ("capture untagged", None, None))
EDITABLE = ("queued", "creating", "checking", "probing", "stalled", "refused", "merging")
TAGS = {"tags home": ("Work Space",), "tags office": ("office",), "tags future": ("Server Future",),
        "tags omit": None, "tags emoji": EMOJI}
TITLES = ("Studio", "Mine")
SERVES = (("serve", None), ("busy", "503"), ("crash", "500"), ("late", "504"), ("denied", "401"))
NOT_APPLIED = ("412", "400", "409", "413", "503", "401")  # answers that settle a create sent


def peer(w, label, node, copy=True):
    s = w.server
    server = replace(s, node=node, older=s.older + (s.node,),
                     bare=s.bare if copy else s.bare | {node.revision})
    return label, replace(w, server=server, peers=w.peers + 1)


def peer_actions(w):
    """Another device's actions on the node: content writes keep a copy.
    Some write the client's own values: a title and tags it saves too."""
    head = w.server.node
    up = replace(head, revision=head.revision + 1)
    if head.state != "trashed":
        yield peer(w, "peer edit", replace(up, payload=replace(head.payload, body="peer")))
        yield peer(w, "peer tags", replace(up, payload=replace(head.payload, tags=("office",))))
        yield peer(w, "peer tags home", replace(up, payload=replace(head.payload, tags=("work-space",))))
        yield peer(w, "peer title", replace(up, payload=replace(head.payload, title="Theirs")))
        yield peer(w, "peer title Mine", replace(up, payload=replace(head.payload, title="Mine")))
        first = w.server.stored(1)
        if first and 1 not in w.server.bare:  # POST .../revisions/1/restore
            yield peer(w, "peer restore", replace(up, payload=replace(first.payload, parent=head.payload.parent)))
        yield peer(w, "peer trash", replace(up, state="trashed"), copy=False)
        yield peer(w, "peer move", replace(up, payload=replace(head.payload, parent=FOLDER)), copy=False)
    if head.payload.tags and "work-space" in head.payload.tags:
        renamed = tuple(sorted(set(head.payload.tags) - {"work-space"} | {"space"}))
        yield peer(w, "peer retag", replace(up, payload=replace(head.payload, tags=renamed)), copy=False)
    yield "peer purge", replace(w, server=replace(w.server, reserved=True), peers=w.peers + 1)


def send(w, client, msg, wire):
    """Set the client and send its request, updating the ghosts from the wire."""
    sent, spent, doubt, live = w.sent, w.spent, w.doubt, w.live
    if client.frozen is not None and client.frozen != w.client.frozen:
        spent = 0
    if msg is not None:
        spent += 1
        live |= {msg.token}
        if msg.kind == "create":
            doubt |= {(msg.token, msg.data)}
            if msg.data not in sent:
                sent += (msg.data,)
    return replace(w, client=client, wire=wire + ((msg,) if msg else ()), sent=sent, spent=spent,
                   doubt=doubt, live=live)


def edit(c, **changes):
    return replace(c, local=replace(c.local, **changes)).after_save()


def enabled(w, bounds=FULL):
    c = w.client
    if c.phase == "empty":
        for label, parent, tags in CAPTURES:
            yield label, replace(w, client=Client(phase="queued", uid=NOTE_ID,
                                                    local=Payload(parent=parent, tags=tags)))
    elif c.phase in EDITABLE and bounds.edits:
        for body in ("A", "B") + ((HUGE,) if bounds.refusable else ()):
            if body != c.local.body:
                yield "save " + body, replace(w, client=edit(c, body=body))
        for title in TITLES:
            if title != c.local.title:
                yield "title " + title, replace(w, client=edit(c, title=title))
        for label, tags in TAGS.items():
            if c.local.tags != tags and (bounds.refusable or tags != EMOJI):
                yield label, replace(w, client=edit(c, tags=tags))
    yield "disconnect" if w.online else "connect", replace(w, online=not w.online)
    if c.local and c.local.parent and not w.parent_known:
        yield "parent ready", replace(w, parent_known=True)
    if c.live is not None:
        # Drop volatile callback ownership. Already queued requests may still commit.
        yield "restart/timeout", replace(w, client=c.restart(), live=frozenset(),
                                         restarted=w.restarted or bool(w.sent))
    if c.phase == "stalled":
        yield "resume", replace(w, client=c.resume(), spent=0)
    if c.phase == "refused":
        yield "retry", replace(w, client=replace(c, phase="queued", refused=None))
    if c.phase == "merging":
        yield "apply", replace(w, client=c.apply())
    eligible = c.phase in ("checking", "creating", "probing") or (
        c.phase == "queued" and (c.local.parent is None or w.parent_known))
    if w.online and eligible and c.live is None and len(w.wire) < WIRE:
        yield "dispatch", send(w, *c.issue(), w.wire)
    if not w.server.parent_valid and w.peers < bounds.peers:
        # Someone makes or untrashes the folder: invalid_parent stops being true.
        yield "folder made", replace(w, server=replace(w.server, parent_valid=True), peers=w.peers + 1)
    if w.server.node and not w.server.reserved and w.peers < bounds.peers:
        yield from peer_actions(w)
    for i, msg in enumerate(w.wire):
        rest = w.wire[:i] + w.wire[i + 1:]
        yield f"drop {msg.token}", replace(w, wire=rest)
        if msg.kind in ("create", "get", "getrev"):
            for verb, fault in SERVES[:1 + 4 * bounds.faults]:
                server, reply = w.server.handle(msg, fault)
                landed = w.landed or (msg.kind == "create" and server.node != w.server.node)
                yield f"{verb} {msg.token}", replace(w, server=server, wire=rest + (reply,), landed=landed)
        elif w.online:
            deliverable = msg.token in w.live
            settled = {d for d in w.doubt if d[0] == msg.token} if deliverable and msg.kind in NOT_APPLIED else set()
            yield f"deliver {msg.token}", replace(w, client=c.receive(msg), wire=rest, doubt=w.doubt - settled,
                                                  taken=w.taken or (deliverable and msg.kind == "412"))


def sent_equal(p, node, parent):
    """The fields a create sends, as the server stores them; the parent only
    when the node read carries one (a head, not a copy)."""
    q = node.payload
    return ((q.body, q.title, q.kind, q.content_type) == (p.body, p.title, p.kind, p.content_type)
            and q.props == stored_props(p.kind, p.props) and q.tags == server_tags(p.tags)
            and (not parent or q.parent == p.parent))


def oracle_bases(w, c, head):
    """Ground truth, not content: revision 1 as stored, when our create made
    the node. One exception no client can tell apart, and only while a create
    we sent may still be unsettled: a revision 1 whose sent fields equal a
    create we sent (the parent too, when the head is revision 1) may be taken
    as ours, as that create would have made it. None: not ours."""
    first = w.server.stored(1)
    if first is None:
        return []
    bases = [first] if w.landed else []
    if w.unsure:
        for p in w.sent:
            if sent_equal(p, first, head.revision == 1):
                taken = replace(first, state="active", payload=replace(first.payload, parent=p.parent))
                if taken not in bases:
                    bases.append(taken)
    return bases


DECISIONS = Counter()


def check_decision(w, v, msg):
    """Precision: a recovery ends where the server's history says it should."""
    c, d = w.client, v.client
    f = c.frozen
    head = c.detail if c.phase == "probing" else msg.data
    if d.phase == "probing":
        assert c.phase == "checking" and w.unsure and head.revision > 1, \
            "create: read revision 1 only past it, and only while a create we sent is unsettled"
        agree = (c.same_meta(head.payload) and (head.payload.body, head.payload.title) == (f.body, f.title)
                 and preview(f.tags or ()) == head.payload.tags)
        assert not (agree and head.revision == 1
                    and (head.state, head.payload.parent) == ("active", f.parent)), \
            "create: probe only when the head does not settle the create"
        return
    if msg.kind in ("404", "norev"):
        if not w.taken:
            assert d.phase == "creating" and msg.kind == "404", "create: a free ID is created"
            return
        DECISIONS["handoff"] += 1
        assert (d.phase, d.detail) == ("handoff", "404") and v.server.reserved, \
            "create: a 404 on an ID shown in use is a dead ID, handed off"
        return
    assert d.phase != "creating" and d.detail != "404", "create: only a 404 creates again or kills the ID"
    if d.phase == "stalled":
        return
    bases = oracle_bases(v, c, head)
    truth = [b for b in bases if v.landed and b.revision == 1][:1]
    outcomes = [(b, merge(doc(b.payload), doc(c.local), doc(head.payload), c.tag_ack)) for b in bases]
    if d.candidate is not None:
        assert d.base is None and d.result in (Review("unavailable"), None), \
            "create: an unprovable record keeps no base, only the candidate"
        assert not truth or d.candidate == truth[0], "create: the candidate is revision 1 as we made it"
    if d.phase == "handoff":
        DECISIONS["handoff"] += 1
        assert (head.state, head.payload.parent) != ("active", f.parent), \
            "create: hand off only for a dead ID or a lifecycle or parent change"
        assert d.candidate is not None or any(d.base == b for b in bases), "create: a handoff carries the true base"
        return
    if outcomes and d.phase != "review":
        assert (head.state, head.payload.parent) == ("active", f.parent), \
            "create: adopt or merge only an active node under the intended parent"
    kept = Doc(c.local.body, effective_tags(c.local.tags, head.payload.tags, c.tag_ack), c.local.title)
    if d.phase == "established":
        adopt = msg.kind == "read" and c.same_meta(head.payload) and (
            (head.payload.body, head.payload.title, head.payload.tags) == (f.body, f.title, preview(f.tags or ())))
        DECISIONS["adopt" if adopt else "rebase"] += 1
        got = Doc(d.local.body, effective_tags(d.local.tags, d.base.payload.tags, d.tag_ack), d.local.title)
        assert d.base == head and any(m == got for _, m in outcomes), \
            f"create: kept the local save where the history merges to {outcomes or 'not ours'}"
    elif d.phase == "merging":
        DECISIONS["merging"] += 1
        assert d.result != kept and d.detail == head and d.frozen == f, "create: merging records head and create"
        assert any(m == d.result and d.base == b for b, m in outcomes), \
            f"create: merged to {d.result} where the history merges to {outcomes or 'not ours'}"
    else:
        assert d.phase == "review", "create: a decision ends a recovery"
        DECISIONS["review"] += 1
        if d.result == Review("identity"):
            assert not bases, "create: identity review only for a node that is not ours"
        elif d.result == Review("unavailable"):
            assert d.candidate is not None and preview(f.tags or ()) == UNVERIFIED or any(
                preview(p.tags or ()) == UNVERIFIED for p in c.doubtful), "create: unprovable only for unprovable tags"
        elif d.result == Review("fields"):
            assert not c.same_meta(head.payload) and any(d.base == b for b in bases), \
                "create: a changed field no merge covers, on the true base"
        else:
            assert any(isinstance(m, Review) and d.base == b for b, m in outcomes), \
                f"create: review where the history merges to {outcomes or 'not ours'}"


def check(w, event, v):
    c, d = w.client, v.client
    if c.uid:
        assert d.uid == c.uid == NOTE_ID, "create: the ID never changes"
    if event.startswith("capture"):
        assert not c.uid and d.local and not d.base and d.phase == "queued", "create: capture queues"
    elif event.startswith("save "):
        assert d.local == replace(c.local, body=event[5:]), "create: a save is recorded"
    elif event.startswith("title "):
        assert d.local == replace(c.local, title=event[6:]), "create: a title save is recorded"
    elif event.startswith("tags "):
        assert d.local == replace(c.local, tags=TAGS[event]), "create: saved tags survive"
    elif event == "apply":
        # The oracle's merge, from the record's create and head and the latest save.
        merges = [merge(doc(b.payload), doc(c.local), doc(c.detail.payload), c.tag_ack)
                  for b in oracle_bases(v, c, c.detail)]
        if d.phase == "review":
            assert any(isinstance(m, Review) for m in merges) and d.local == c.local, \
                "create: an apply reviews only a conflict"
        else:
            assert any(not isinstance(m, Review) and (d.local.body, d.local.title) == (m.text, m.title)
                       and (c.local.tags is None or d.local.tags == m.tags) for m in merges), \
                "create: apply writes the merge"
            assert (d.phase, d.base) == ("established", c.detail), "create: apply takes the head"
        if c.local.tags is None:
            assert d.local.tags is None, "create: apply keeps an omitted tags property omitted"
    else:
        assert d.local == c.local, "create: only a save or an apply changes the local copy"
    if c.frozen and d.frozen:
        assert d.frozen == c.frozen, "create: the frozen create never changes"
    new = [m for m in v.wire if m not in w.wire and m.kind in ("create", "get", "getrev")]
    if c.phase == "handoff" and c.detail == "404":
        assert not new and d.phase == "handoff", "create: no request is sent to a dead ID"
    for msg in new:
        assert msg.uid == c.uid and msg.token > c.serial, "create: each request gets a fresh token"
        if msg.kind == "create":
            assert msg.data == (c.frozen or c.local), "create: a resend is the frozen create"
            assert not msg.data.parent or w.parent_known, "create: a child waits for its parent"
            assert not w.taken, "create: once the ID is known in use, nothing creates it again"
        else:
            assert w.taken, "create: read only once a 412 showed the ID in use"
    if event == "resume":
        assert d.sends == 0, "create: a resume resets the count"
    assert v.spent <= ATTEMPT_BUDGET, "create: the budget bounds requests between resumes"
    if d.frozen and d.phase in ("checking", "probing", "stalled"):
        assert d.unresolved == v.unsure, \
            "create: unresolved exactly when a create is unsettled on the wire, or a restart lost what was known"
    if event == "restart/timeout" and c.frozen:
        assert c.frozen in d.doubtful, "create: a restart remembers the frozen create as doubtful"
    if d.phase == "stalled":
        assert d.result in ("budget", "401"), "create: a stall records why"
    if event.split()[0] in ("serve", "busy", "crash", "late", "denied") and (w.server.node or w.server.reserved):
        assert v.server == w.server  # Replays cannot change any occupied slot.
    if event.startswith("deliver"):
        msg = next(m for m in w.wire if event == f"deliver {m.token}")
        if msg.token != c.live:
            assert c == d, "create: a retired token's answer changes nothing"
        elif msg.kind == "401":
            assert (d.phase, d.result, d.frozen) == ("stalled", "401", c.frozen), "create: a 401 stalls, frozen"
        elif msg.kind in FAULTS and c.phase != "creating":
            assert (d.phase, d.frozen) == (c.phase, c.frozen), "create: a faulted read is read again"
        elif msg.kind == "412":
            assert d.phase == "checking" and d.base is None, "create: a 412 reads the node"
        elif msg.kind in REFUSED:
            assert d.error == msg.kind and not d.frozen, "create: a refusal is recorded and retires the create"
            # What could still land is remembered, so the client knows its own node.
            assert all(m.data in d.doubtful for m in v.wire if m.kind == "create"), \
                "create: after a refusal, every create still on the wire is doubtful"
        if d.phase == "established" and c.phase != d.phase and msg.kind in ("201", "read"):
            assert msg.data == d.base and d.base.state == "active", "create: adopt only an active node"
            assert d.base.payload.parent == c.frozen.parent, "create: adopt only under the intended parent"
            if msg.kind == "read":
                # Adopted as the frozen create, or rebased on an earlier create we sent.
                q = d.base.payload
                assert any(q.tags == preview(p.tags or ()) for p in (c.frozen,) + c.doubtful), \
                    "create: recovery agrees on tags"
                assert any((q.body, q.title, q.parent) == (p.body, p.title, p.parent) and c.same_meta(q, p)
                           for p in (c.frozen,) + c.doubtful), "create: recovery agrees on the fields sent"
        if (msg.token == c.live and c.phase in ("checking", "probing")
                and msg.kind not in ("412", "401") + FAULTS):
            check_decision(w, v, msg)
    if d.phase == "established":
        assert d.base is not None, "create: established has a base"
    if d.base is not None:
        assert d.phase in ("established", "merging", "review", "handoff"), "create: a base only once known"
        held = v.server.stored(d.base.revision)
        assert held and doc(held.payload) == doc(d.base.payload), \
            "create: a recorded base is content the server held"
    if d.phase == "refused":
        assert (d.refused and replace(d.local, tags=None) == replace(d.refused, tags=None)
                and set(d.local.tags or ()) == set(d.refused.tags or ())), \
            "create: refused holds only while the latest save is the refused create"
    if d.phase in ("review", "handoff"):
        assert d.detail and d.local and d.live is None, "create: review and handoff keep their inputs"
        assert d.frozen, "create: review and handoff keep the frozen create"


def step(w, event, bounds=FULL):
    for label, v in enabled(w, bounds):
        if label == event:
            check(w, event, v)
            return v
    raise AssertionError(f"Unavailable {event} in {w}")


def trace(*events, server=Server()):
    w = World(server=server)
    for event in events:
        w = step(w, event)
    return w


def upload_handoff(c):
    """Carry the observed canonical base, raw local tags and acknowledgment."""
    upload = run_path(str(Path(__file__).with_name("check-note-upload.py")))
    node = c.base
    base = upload["Version"](node.revision, node.payload.body, node.payload.tags, node.state,
                             node.payload.parent, node.payload.title)
    client = upload["Client"](local=c.local.body, tags=c.local.tags, title=c.local.title, generation=2,
                              base=base, tag_ack=c.tag_ack)
    return upload["World"](client=client, history=(base,))


def check_upload_handoff(c):
    upload = run_path(str(Path(__file__).with_name("check-note-upload.py")))
    world = upload_handoff(c)
    assert world.client.state == "pending"
    for event in ("dispatch", "serve 1", "deliver 1"):
        world = upload["step"](world, event)
    assert world.client.state == "clean"
    assert world.history[-1] == upload["Version"](2, "B", c.base.payload.tags, title=c.base.payload.title)


def scenarios():
    start = ("capture", "connect", "dispatch")
    w = trace("capture", "save B", "connect", "dispatch", "serve 1", "deliver 1")
    assert w.client.base.payload.body == "B" and w.client.base.payload == w.client.local

    w = trace(*start, "serve 1", "drop 1", "disconnect", "save B", "restart/timeout",
              "connect", "dispatch", "serve 2", "deliver 2", "dispatch", "serve 3", "deliver 3")
    assert w.client.base == Node(Payload()) and w.client.local.body == "B"
    check_upload_handoff(w.client)

    w = trace(*start, "restart/timeout", "dispatch", "serve 2", "deliver 2", "serve 1", "deliver 1")
    assert w.server.node.revision == 1 and w.client.base == w.server.node

    w = trace(*start, "drop 1", "restart/timeout", "save B", "dispatch", "serve 2", "deliver 2")
    assert w.client.base == Node(Payload()) and w.client.local.body == "B"

    # A lost 201 and a peer edit: revision 1 is ours, so the edit merges (O2).
    w = trace(*start, "serve 1", "peer edit", "drop 1", "restart/timeout", "dispatch",
              "serve 2", "deliver 2", "dispatch", "serve 3", "deliver 3",
              "dispatch", "serve 4", "deliver 4", "apply")
    assert (w.client.phase, w.client.local.body, w.client.base) == ("established", "peer", w.server.node)

    # The first create answered 412: the ID was in use before any create of ours.
    occupied = (*start, "serve 1", "deliver 1", "dispatch", "serve 2", "deliver 2")
    w = trace(*occupied, server=Server(reserved=True))
    assert (w.client.phase, w.client.detail) == ("handoff", "404") and w.server.reserved
    for other in (Node(Payload()), Node(Payload(title="Other")), Node(Payload(kind="task")),
                  Node(Payload(content_type="text/plain")), Node(Payload(props=(("at", "2026-01-02"),)))):
        w = trace(*occupied, server=Server(node=other))
        assert (w.client.phase, w.client.detail, w.client.result) == ("review", other, Review("identity"))

    # The first create lost: revision 1 says whose node it is.
    lost = (*start, "drop 1", "restart/timeout", "dispatch", "serve 2", "deliver 2", "dispatch", "serve 3",
            "deliver 3")
    first = Node(Payload())
    w = trace(*lost, "dispatch", "serve 4", "deliver 4",
              server=Server(node=Node(Payload(), 3), older=(first, Node(Payload(), 2))))
    assert w.client.base == Node(Payload(), 3)
    w = trace(*lost, server=Server(node=Node(Payload(parent=PROJECT_ID))))
    assert (w.client.phase, w.client.result) == ("review", Review("identity"))
    trashed = Node(Payload(), 2, "trashed")
    w = trace(*lost, "dispatch", "serve 4", "deliver 4", server=Server(node=trashed, older=(first,)))
    assert (w.client.phase, w.client.detail, w.client.base) == ("handoff", trashed, first)

    w = trace("capture child", "connect")
    assert "dispatch" not in dict(enabled(w))
    for event in ("parent ready", "dispatch", "serve 1", "deliver 1"):
        w = step(w, event)
    assert w.client.base.payload.parent == PROJECT_ID

    w = trace("capture child", "connect", "parent ready", "dispatch", "serve 1", "deliver 1",
              server=Server(parent_valid=False))
    assert (w.client.phase, w.client.error) == ("refused", "409") and w.server.node is None


RECOVERY_BOUND = 32
ENDS = ("empty", "established", "review", "handoff", "refused")


def settle(w, known):
    """Restore connectivity and parent availability, then drain FIFO without new edits."""
    path = set()
    while w not in known:
        assert w not in path and len(path) < RECOVERY_BOUND, "Recovery failed to terminate"
        path.add(w)
        c = w.client
        if not w.online:
            event = "connect"
        elif w.wire:
            msg = w.wire[0]
            verb = "serve" if msg.kind in ("get", "getrev", "create") else "deliver"
            event = f"{verb} {msg.token}"
        elif c.phase in ENDS:
            break
        elif c.live is not None:
            event = "restart/timeout"
        elif c.phase == "queued" and c.local.parent and not w.parent_known:
            event = "parent ready"
        elif c.phase == "stalled":
            event = "resume"
        elif c.phase == "merging":
            event = "apply"
        else:
            event = "dispatch"
        w = step(w, event, DRAIN)
    known.update(path)


SEEDS = (Server(), Server(reserved=True), Server(node=Node(Payload())),
         Server(node=Node(Payload(title="Other"))), Server(parent_valid=False))


def explore(depth, bounds, seeds=None):
    DECISIONS.clear()
    seeds = seeds() if seeds else [World(server=s) for s in SEEDS]
    paths = {w: None for w in seeds}
    queue = deque((w, 0) for w in seeds)
    transitions = 0
    while queue:
        w, level = queue.popleft()
        if level == depth:
            continue
        for event, v in enabled(w, bounds):
            transitions += 1
            try:
                check(w, event, v)
            except AssertionError as error:
                path = [event]
                while paths[w]:
                    w, event = paths[w]
                    path.append(event)
                raise AssertionError(f"Counterexample ({error}): " + " -> ".join(reversed(path)))
            if v not in paths:
                paths[v] = (w, event)
                queue.append((v, level + 1))
    known = set()
    for w in paths:
        try:
            settle(w, known)
        except AssertionError as error:
            path = []
            while paths[w]:
                w, event = paths[w]
                path.append(event)
            raise AssertionError(f"{error} after: " + " -> ".join(reversed(path)))
    reached = {w.client.phase for w in paths} | {w.client.phase for w in known}
    return len(paths), transitions, reached, Counter(DECISIONS)


MIDFLIGHT_DEPTH = 6
PHASES = {"empty", "queued", "creating", "checking", "probing", "stalled", "established",
          "merging", "review", "handoff", "refused"}
# A child refused for its parent, then saved again, while its earlier create
# may still land: before the folder is made, after the earlier create landed,
# and once the new create's 412 is read. Built when explored, not on import,
# so a broken check fails the exploration, not every importer.
REFUSED_CHILD = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                 "serve 2", "deliver 2", "save B")
MIDFLIGHT = (REFUSED_CHILD, REFUSED_CHILD + ("folder made", "serve 1"),
             REFUSED_CHILD + ("folder made", "serve 1", "dispatch", "serve 3", "deliver 3"))


def midflight_seeds():
    return [trace(*events, server=Server(parent_valid=False)) for events in MIDFLIGHT]


EXPLORATIONS = (("every peer action, refusal and fault", 8, FULL, PHASES, None),
                ("mid-flight, a refused child saved again, two peer actions and every fault", MIDFLIGHT_DEPTH,
                 Bounds(peers=2), PHASES - {"empty"}, midflight_seeds))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are enabled.")
    scenarios()
    print("Offline capture, replay, conflict, identity, refusal and parent scenarios passed.")
    for label, depth, bounds, expected, seeds in EXPLORATIONS:
        states, transitions, reached, decisions = explore(depth, bounds, seeds)
        assert reached == expected, f"{label}: reached {sorted(reached)}"
        print(f"{label.capitalize()}, depth {depth}: {states:,} states, {transitions:,} transitions; "
              f"FIFO recovery passed.")
        print("  Oracle agreed with every recovery decision: "
              + ", ".join(f"{decisions[k]:,} {k}" for k in
                          ("adopt", "rebase", "merging", "review", "handoff")) + ".")
    print(f"Bounds: {len(SEEDS)} initial server configurations with {FULL.peers} peer action to depth "
          f"{EXPLORATIONS[0][1]}; {len(MIDFLIGHT)} mid-flight seeds with 2 peer actions to depth {MIDFLIGHT_DEPTH}; "
          f"recovery settles in fewer than {RECOVERY_BOUND} steps from every state. Attempt budget "
          f"{ATTEMPT_BUDGET} requests between resumes; at most {WIRE} requests on the wire.")
