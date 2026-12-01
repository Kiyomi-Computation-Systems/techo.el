"""Offline Note creation model. Run with Python 3.10+ from any directory.

Slice 0c, round 5: every create carries a request ID (Techo-Request-Id), the
server's planned slice 10, not built and not at the pin eec26de. A lost
answer is followed by the same create with the same ID: a server that keeps
the contract replays it if it landed. A create refused while a copy may be in
flight is given up, and its fate is asked of GET /v1/requests/{id}. An
answer without the echo comes from a server that ignored the header: the
client then adopts only a node provably its own, and reviews the rest. The
oracle knows which of the client's IDs made the node.
"""

from collections import Counter, deque
from dataclasses import dataclass, replace
from pathlib import Path
from runpy import run_path
from typing import NamedTuple
from tag_model import Content, Review, effective_tags, preview, reconcile, same_raw, server_tags


NOTE_ID = "019ae000-0000-7000-8000-000000000001"
PROJECT_ID = "019ae000-0000-7000-8000-000000000002"
FOLDER = "019ae000-0000-7000-8000-0000000000f0"  # where a peer moves the node
EMOJI = ("❤️",)   # U+2764 U+FE0F: a tag the server refuses (400)
HUGE = "huge"    # stands for a body over 1 MiB (413)

REFUSED = ("400", "409", "413")  # this send was not applied: retire the create
UNKNOWN = ("500", "504")         # may have committed: send the same create again
FAULTS = ("503", "500", "504")   # a read that failed: read again
ATTEMPT_BUDGET = 4               # requests for one frozen create before it stalls
WIRE = 2                         # requests on the wire, at most, when sending one
DEFAULTS = {"task": (("status", "TODO"),)}  # props a create answer fills in
READS = {"checking": "get", "fetching": "getrev", "looking": "lookup"}
LIVE = ("creating",) + tuple(READS)
MERGE_REVIEWS = ("prose", "title", "normalization", "tag-cap")  # what a merge itself cannot decide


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
    data: Payload | Node | tuple | None = None
    rid: str | None = None  # a create's request ID, or the ID a lookup asks about
    echo: bool = False      # the answer carried the request ID back: this server keeps the contract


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
    rid: str | None = None             # the frozen create's request ID, recorded before the first send
    ids: int = 0                       # request IDs made so far: each freeze takes a new one
    base: Node | None = None           # established: the agreed base; else the true base, once known
    detail: str | Node | None = None   # the observed head, or why the ID is dead
    serial: int = 0
    live: int | None = None
    tag_ack: tuple | None = None
    sends: int = 0                     # requests for the frozen create, for the budget
    unresolved: bool = False           # a send may have made the node: no answer, a 500, a 504, a restart
    refused: Payload | None = None     # the retired create a new save must differ from
    error: str | None = None           # durable: the last refusal, until the next freeze
    result: Doc | Review | str | None = None  # the merge, the review, or why it stalled
    given_up: tuple = ()               # per ID: (ID, parent) of refused creates a copy of which may land
    outcome: tuple | None = None       # (ID, 1) made the node, or (ID, None) never will: only from an echo
    under: str | None = None           # the parent the create that made the node sent
    stage: str | None = None           # the live phase a stall resumes

    def holds(self, payload):
        return (replace(self.local, tags=None) == replace(payload, tags=None)
                and same_raw(self.local.tags, payload.tags))

    def after_save(self):
        """A refusal blocks only its own content: a save that differs frees the Note."""
        if self.phase == "refused" and not self.holds(self.refused):
            return replace(self, phase="queued", refused=None)
        return self

    def same_meta(self, payload):
        """The fields sent that no merge covers: kind, content type, props."""
        f = self.frozen
        return ((payload.kind, payload.content_type) == (f.kind, f.content_type)
                and preview_props(f.kind, f.props) == payload.props)

    def agrees(self, node):
        """Revision 1 shows every field the frozen create sent, provably."""
        f = self.frozen
        return (self.same_meta(node.payload) and (node.payload.body, node.payload.title) == (f.body, f.title)
                and preview(f.tags or ()) == node.payload.tags and node.revision == 1
                and (node.state, node.payload.parent) == ("active", f.parent))

    def issue(self):
        if self.frozen is not None and self.sends >= ATTEMPT_BUDGET:
            stage = self.phase if self.phase in LIVE else "creating"
            return replace(self, phase="stalled", stage=stage, result="budget"), None
        token = self.serial + 1
        sends = self.sends + 1 if self.frozen else 1
        if self.phase in READS:
            kind = READS[self.phase]
            rid = self.given_up[0][0] if kind == "lookup" else None
            return replace(self, serial=token, live=token, sends=sends), Message(kind, token, self.uid, None, rid)
        c = self
        if self.frozen is None:
            # A new freeze takes a new ID (rule 8), recorded with the create before it is sent.
            c = replace(self, frozen=self.local, rid=f"c{self.ids + 1}", ids=self.ids + 1, error=None,
                        unresolved=False, outcome=None, under=None)
        c = replace(c, phase="creating", serial=token, live=token, sends=sends, result=None)
        return c, Message("create", token, self.uid, c.frozen, c.rid)

    def restart(self):
        """Timeout or restart: a send may be out that the durable record does not show."""
        return replace(self, live=None, unresolved=self.unresolved or self.frozen is not None)

    def resume(self):
        """Send again what was out when it stalled: the create, or the read."""
        return replace(self, phase=self.stage, sends=0, result=None)

    def landed(self, rid, parent):
        """One of our IDs made the node: no other create of ours can land now."""
        return replace(self, outcome=(rid, 1), given_up=(), under=parent)

    def receive(self, msg):
        if msg.token != self.live or msg.uid != self.uid:
            return self
        c = replace(self, live=None)
        if msg.kind == "401":
            # Not applied. Authentication is slice 0f; resume sends the same request.
            return replace(c, phase="stalled", stage=c.phase, result="401")
        if c.phase != "creating":
            return c.read(msg)
        if msg.kind == "201":
            return c.establish(msg.data, True)  # an applied answer is true on any server (N5)
        if msg.kind == "replay":
            # The same create landed earlier: the node is ours.
            r, node = msg.data
            c = c.landed(c.rid, c.frozen.parent)
            if node is None:
                return replace(c, phase="handoff", detail="404")  # purged since: the ID is dead (0h)
            if node.revision == r:
                return c.establish(replace(node, payload=replace(node.payload, body=c.frozen.body)), True)
            return replace(c, phase="fetching")
        if msg.kind == "412":
            if not msg.echo:
                return replace(c, phase="checking")  # no promise: the fallback decides on the head
            # This create did not land and never will. Did a given-up one?
            c = replace(c, outcome=(c.rid, None))
            if c.given_up:
                return replace(c, phase="checking")  # rule 9: the head first, then each given-up ID
            return replace(c, phase="review", result=Review("identity"))
        if msg.kind in REFUSED:
            return c.refuse(msg.kind, msg.echo)
        # 503: not applied; 500, 504: may have made the node. The same create again.
        return replace(c, unresolved=c.unresolved or msg.kind in UNKNOWN)

    def read(self, msg):
        """An answer to a lookup, to a read of revision 1, or to a read of the head."""
        if msg.kind in FAULTS:
            return self  # read again
        if self.phase == "looking":
            gid, parent = self.given_up[0]
            if msg.kind == "found":
                c = self.landed(gid, parent)
                return replace(c, phase="handoff", detail="404") if msg.data[1] is None else replace(c, phase="fetching")
            # Not so far; and an echoed 412 showed the ID in use, so never.
            if self.given_up[1:]:
                return replace(self, given_up=self.given_up[1:])
            if self.detail == "404":
                return replace(self, given_up=(), phase="handoff")  # not ours, and gone: the ID is dead
            return replace(self, given_up=(), phase="review", result=Review("identity"))
        if self.outcome is not None and self.outcome[1] is None:
            # After a final 412: the head just read, then each given-up ID (rule 9).
            return replace(self, phase="looking", detail="404" if msg.kind == "404" else msg.data)
        if msg.kind in ("404", "norev"):
            # The node under our ID is gone: the ID is dead for everyone (0h).
            return replace(self, phase="handoff", detail="404")
        if msg.kind == "rev":
            # Revision 1 as stored; a copy keeps no state or parent: ours was active, under its parent.
            first = msg.data
            base = Node(replace(first.payload, parent=self.under), 1, "active")
            return replace(self, phase="checking", base=base,
                           tag_ack=self.acknowledge(base) if self.outcome[0] == self.rid else None)
        head = msg.data
        if self.outcome is not None:
            return replace(self, detail=head).decide(head)
        # No echo: adopt only a revision 1 provably the frozen create, while a send
        # may have made it and the latest save still is it; review anything else.
        if self.unresolved and self.holds(self.frozen) and self.agrees(head):
            return self.establish(head, False)
        return replace(self, phase="review", detail=head, result=Review("identity"))

    def acknowledge(self, node):
        f = self.frozen
        if same_raw(self.local.tags, f.tags) and f.tags is not None and f.tags != node.payload.tags:
            return (f.tags, node.payload.tags)
        return None

    def establish(self, node, known):
        """Take node as the base; known: our create made it, as a 201 or a
        replay says, rather than a head that only looks like it."""
        c = self.landed(self.rid, self.frozen.parent) if known else self
        return replace(c, phase="established", base=node, frozen=None, sends=0, tag_ack=self.acknowledge(node),
                       detail=None)

    def refuse(self, code, echo):
        held = self.holds(self.frozen)
        c = self
        if echo and self.unresolved:
            # Not at that moment: a copy still out may land later. Ask, never resend.
            c = replace(c, given_up=c.given_up + ((c.rid, c.frozen.parent),))
        elif echo:
            c = replace(c, outcome=(c.rid, None))  # every send answered: none landed
        return replace(c, phase="refused" if held else "queued", frozen=None, sends=0,
                       refused=self.frozen if held else None, error=code)

    def decide(self, head):
        """Revision 1 is ours and the true base. State and parent first, then the
        fields no merge covers, then the merge."""
        f = self.frozen
        if (head.state, head.payload.parent) != ("active", f.parent):
            return replace(self, phase="handoff")
        if not self.same_meta(head.payload):
            return replace(self, phase="review", result=Review("fields"))
        merged = merge(doc(self.base.payload), doc(self.local), doc(head.payload), self.tag_ack)
        if isinstance(merged, Review):
            return replace(self, phase="review", result=merged)
        kept = Doc(self.local.body, effective_tags(self.local.tags, head.payload.tags, self.tag_ack),
                   self.local.title)
        if merged == kept:
            return replace(self, phase="established", base=head, frozen=None, sends=0, detail=None)
        return replace(self, phase="merging", sends=0, result=merged)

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
    modern: bool = True      # keeps slice 10's contract; else ignores the header
    stamps: frozenset = frozenset()  # (ID, revision): the change each create's ID made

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
        when modern, the request ID before the node is read (a replay); then
        412, then the parent (409). A modern server echoes the ID on every
        answer its create route makes; a fault is modelled without it."""
        assert msg.uid == NOTE_ID
        if fault in ("401", "503", "500") or (fault == "504" and msg.kind != "create"):
            return self, replace(msg, kind=fault, data=None)
        gone = self.reserved or self.node is None
        shown = None if gone else replace(self.node, payload=replace(self.node.payload, body=None))
        if msg.kind == "get":
            kind = "404" if gone else "read"
            return self, replace(msg, kind=kind, data=None if gone else self.node)
        if msg.kind == "getrev":
            first = None if gone else self.revision(1)
            return self, replace(msg, kind="rev" if first else "norev", data=first)
        made = [r for rid, r in self.stamps if rid == msg.rid] if self.modern else []
        if msg.kind == "lookup":
            # GET /v1/requests/{id}: the change that ID made, or its own 404: not so far.
            if not self.modern:
                return self, replace(msg, kind="404", data=None)
            if made:
                return self, replace(msg, kind="found", data=(made[0], shown), echo=True)
            return self, replace(msg, kind="unknown", data=None, echo=True)
        assert msg.kind == "create"  # PUT with If-None-Match: *
        echo = self.modern
        if msg.data.tags is not None and EMOJI[0] in msg.data.tags:
            return self, replace(msg, kind="400", data=None, echo=echo)
        if msg.data.body == HUGE:
            return self, replace(msg, kind="413", data=None, echo=echo)
        if made:
            # The same create: change nothing; answer the change and the node as it is now.
            return self, replace(msg, kind="replay", data=(made[0], shown), echo=True)
        if self.node or self.reserved:
            return self, replace(msg, kind="412", data=None, echo=echo)
        if msg.data.parent and not self.parent_valid:
            return self, replace(msg, kind="409", data=None, echo=echo)
        node = Node(replace(msg.data, tags=server_tags(msg.data.tags)))
        node = replace(node, payload=replace(node.payload, props=stored_props(msg.data.kind, msg.data.props)))
        server = replace(self, node=node, stamps=self.stamps | ({(msg.rid, 1)} if self.modern else set()))
        if fault == "504":
            return server, replace(msg, kind="504", data=None)
        return server, replace(msg, kind="201", data=node, echo=echo)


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
    maker: str | None = None       # which of our IDs made the node, if one did
    requests: frozenset = frozenset()   # (ID, create) for each create sent
    abandoned: frozenset = frozenset()  # every ID the client has given up
    never: frozenset = frozenset()      # IDs the client has concluded will never land
    spent: int = 0                 # requests since the frozen create's first send or a resume
    current: str | None = None     # the ID of the latest create sent
    doubt: frozenset = frozenset() # its tokens no "not applied" answer settled while deliverable
    live: frozenset = frozenset()  # tokens sent since the last restart: their answers are delivered
    restarted: bool = False        # a restart after that create went out
    taken: bool = False            # a delivered answer showed the ID in use: a 412, a replay, a lookup hit
    headed: bool = False           # the head was read (or its 404 answered) since the last echoed 412
    evidence: bool = False         # an echoed 412 to a create of this node was delivered
    asked: frozenset = frozenset() # lookup tokens sent once the evidence and a head read were known
    dead: bool = False             # a delivered answer showed the node gone

    @property
    def unsure(self):
        """Whether a send of the current create may have made the node, as far
        as the client can know: one is unsettled, or a restart lost what it knew."""
        return self.restarted or bool(self.doubt)


# Capture at the top level or under a Project; the last omits the tags property.
CAPTURES = (("capture", None, ()), ("capture child", PROJECT_ID, ()), ("capture untagged", None, None))
EDITABLE = ("queued", "stalled", "refused", "merging") + LIVE
TAGS = {"tags home": ("Work Space",), "tags office": ("office",), "tags future": ("Server Future",),
        "tags omit": None, "tags emoji": EMOJI}
TITLES = ("Studio", "Mine")
SERVES = (("serve", None), ("busy", "503"), ("crash", "500"), ("late", "504"), ("denied", "401"))
NOT_APPLIED = ("412", "400", "409", "413", "503", "401")  # answers that settle a create sent
REQUESTS = ("create", "get", "getrev", "lookup")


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
        yield peer(w, "peer props", replace(up, payload=replace(head.payload, props=(("at", "2026-01-02"),))))
        first = w.server.stored(1)
        if first and 1 not in w.server.bare:  # POST .../revisions/1/restore
            yield peer(w, "peer restore", replace(up, payload=replace(first.payload, parent=head.payload.parent)))
        yield peer(w, "peer trash", replace(up, state="trashed"), copy=False)
        yield peer(w, "peer move", replace(up, payload=replace(head.payload, parent=FOLDER)), copy=False)
    if head.payload.tags and "work-space" in head.payload.tags:
        renamed = tuple(sorted(set(head.payload.tags) - {"work-space"} | {"space"}))
        yield peer(w, "peer retag", replace(up, payload=replace(head.payload, tags=renamed)), copy=False)
    yield purge(w)


def purge(w):
    """DELETE /v1/nodes/{id} purges only a trashed node, at its revision + 1
    (docs/api.md:271): a peer purging an active node trashes it first, two
    revisions, neither keeping a copy."""
    s = w.server
    head, older, bare = s.node, s.older, s.bare
    if head.state != "trashed":
        older, head = older + (head,), replace(head, revision=head.revision + 1, state="trashed")
        bare |= {head.revision}
    gone = replace(head, revision=head.revision + 1, state="purged")
    server = replace(s, node=gone, older=older + (head,), bare=bare | {gone.revision}, reserved=True)
    return "peer purge", replace(w, server=server, peers=w.peers + 1)


def send(w, client, msg, wire):
    """Set the client and send its request, updating the ghosts from the wire."""
    spent, doubt, live, current, restarted, requests = w.spent, w.doubt, w.live, w.current, w.restarted, w.requests
    asked = w.asked | ({msg.token} if msg and msg.kind == "lookup" and w.evidence and w.headed else set())
    if client.frozen is not None and client.frozen != w.client.frozen:
        spent = 0
    if msg is not None:
        spent += 1
        live |= {msg.token}
        if msg.kind == "create":
            if msg.rid != current:
                current, doubt, restarted = msg.rid, frozenset(), False
            doubt |= {msg.token}
            requests |= {(msg.rid, msg.data)}
    return replace(w, client=client, wire=wire + ((msg,) if msg else ()), spent=spent, doubt=doubt, live=live,
                   current=current, restarted=restarted, requests=requests, asked=asked)


def edit(c, **changes):
    return replace(c, local=replace(c.local, **changes)).after_save()


def beliefs(w, c, d):
    """The IDs the client has just concluded will never land: a final 412 or
    refusal, and the given-up IDs it drops once the node's maker is known."""
    gone = {rid for rid, _ in c.given_up} - {rid for rid, _ in d.given_up}
    if d.outcome != c.outcome and d.outcome is not None:
        gone |= {d.outcome[0]} if d.outcome[1] is None else set()
        gone -= {d.outcome[0]} if d.outcome[1] is not None else set()
    return gone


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
                                         restarted=w.restarted or w.current is not None)
    if c.phase == "stalled":
        yield "resume", replace(w, client=c.resume(), spent=0)
    if c.phase == "refused":
        yield "retry", replace(w, client=replace(c, phase="queued", refused=None))
    if c.phase == "merging":
        yield "apply", replace(w, client=c.apply())
    eligible = c.phase in LIVE or (c.phase == "queued" and (c.local.parent is None or w.parent_known))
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
        if msg.kind in REQUESTS:
            for verb, fault in SERVES[:1 + 4 * bounds.faults]:
                server, reply = w.server.handle(msg, fault)
                made = msg.kind == "create" and server.node != w.server.node
                yield f"{verb} {msg.token}", replace(w, server=server, wire=rest + (reply,),
                                                     maker=msg.rid if made else w.maker)
        elif w.online:
            deliverable = msg.token in w.live
            settled = {msg.token} if deliverable and msg.kind in NOT_APPLIED else set()
            d = c.receive(msg)
            shows = msg.kind in ("412", "replay", "found")
            headed = (w.headed and not (deliverable and msg.kind == "412" and msg.echo)
                      or deliverable and msg.kind in ("read", "404"))
            gone = msg.kind in ("404", "norev") or msg.kind in ("replay", "found") and msg.data[1] is None
            yield f"deliver {msg.token}", replace(
                w, client=d, wire=rest, doubt=w.doubt - settled, taken=w.taken or (deliverable and shows), headed=headed,
                evidence=w.evidence or (deliverable and msg.kind == "412" and msg.echo),
                dead=w.dead or (deliverable and gone), never=w.never | beliefs(w, c, d),
                abandoned=w.abandoned | {rid for rid, _ in d.given_up})


def own(d):
    """Whether a decision takes the node as the client's own."""
    return not (d.phase == "review" and d.result == Review("identity"))


def dead(d):
    return d.phase == "handoff" and d.detail == "404"


def server_kind(w):
    return "with the ID" if w.server.modern else "without it"


DECISIONS = Counter()  # (server kind, decision)
REVIEWS = Counter()    # (server kind, reason)


def check_decision(w, v, msg):
    """Precision: a recovery ends where the server's history says it should.
    With the echo the client must match the oracle exactly; without it, a
    review is allowed whenever the outcome is uncertain, a wrong merge never."""
    c, d = w.client, v.client
    kind = server_kind(v)
    truth = v.server.stored(1) if v.maker else None
    if d.phase in ("refused", "queued"):
        return
    if d.phase in LIVE + ("stalled",):
        if d.phase == "fetching":
            assert v.maker == d.outcome[0], "create: fetch revision 1 only once one of our IDs made it"
        if c.phase == "fetching" and d.phase == "checking":
            assert d.base == truth, "create: revision 1 as our create made it is the true base"
        return
    assert not d.given_up, "Rule 9: every given-up ID is settled before a decision"
    if msg.kind in ("404", "norev"):
        assert dead(d), "create: a 404 to a read of the node hands off a dead ID"
    if v.server.modern and not dead(d):
        # S4: after a final answer, the node is taken as ours exactly when one of our IDs made it.
        assert own(d) == (v.maker is not None), "S4: mine is mine"
    if dead(d):
        DECISIONS[kind, "dead"] += 1
        assert v.server.reserved and w.taken | (msg.kind in ("412", "replay", "found")), \
            "create: an ID is dead only once it was shown in use and is gone"
        return
    if d.phase == "review" and d.result == Review("identity"):
        REVIEWS[kind, "identity" if v.maker is None else "identity, needless"] += 1
        assert v.maker is None or not v.server.modern, "create: identity review only for a node that is not ours"
        return
    head = msg.data if msg.kind in ("read", "201") else v.server.node
    if c.outcome is None and msg.kind == "read":
        # The fallback, which may only adopt revision 1 provably the frozen create.
        f = c.frozen
        stored = replace(f, tags=server_tags(f.tags), props=stored_props(f.kind, f.props))
        assert (d.phase == "established" and d.base == head == Node(stored) and c.holds(f) and w.unsure), \
            "create: without the echo, adopt only revision 1 exactly as the frozen create stores, while a send may have made it"
        DECISIONS[kind, "adopt" if v.maker else "adopt, not ours"] += 1
        return
    if d.phase == "established" and msg.kind in ("201", "replay"):
        DECISIONS[kind, "created" if msg.kind == "201" else "replayed"] += 1
        assert d.base == truth, "create: revision 1 as our create made it is the base"
        return
    outcome = merge(doc(truth.payload), doc(c.local), doc(head.payload), c.tag_ack)
    kept = Doc(c.local.body, effective_tags(c.local.tags, head.payload.tags, c.tag_ack), c.local.title)
    if d.phase == "handoff":
        DECISIONS[kind, "handoff"] += 1
        assert (head.state, head.payload.parent) != ("active", c.frozen.parent) and d.base == truth, \
            "create: hand off a lifecycle or parent change with the true base"
        return
    assert (head.state, head.payload.parent) == ("active", c.frozen.parent), \
        "create: adopt or merge only an active node under the intended parent"
    if d.phase == "established":
        DECISIONS[kind, "rebase"] += 1
        got = Doc(d.local.body, effective_tags(d.local.tags, d.base.payload.tags, d.tag_ack), d.local.title)
        assert d.base == head and got == outcome, f"create: kept the local save where the history merges to {outcome}"
    elif d.phase == "merging":
        DECISIONS[kind, "merging"] += 1
        assert d.result == outcome != kept and d.base == truth and d.detail == head, \
            f"create: merged to {d.result} where the history merges to {outcome}"
    else:
        assert d.phase == "review", "create: a decision ends a recovery"
        REVIEWS[kind, d.result.reason] += 1
        if d.result == Review("fields"):
            assert not c.same_meta(head.payload) and d.base == truth, \
                "create: a changed field no merge covers, on the true base"
        else:
            assert d.result == outcome and d.base == truth, f"create: review where the history merges to {outcome}"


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
        # The oracle's merge, from revision 1 as our create made it, the record's head and the latest save.
        merged = merge(doc(v.server.stored(1).payload), doc(c.local), doc(c.detail.payload), c.tag_ack)
        if d.phase == "review":
            assert isinstance(merged, Review) and d.local == c.local, "create: an apply reviews only a conflict"
        else:
            assert (not isinstance(merged, Review) and (d.local.body, d.local.title) == (merged.text, merged.title)
                    and (c.local.tags is None or d.local.tags == merged.tags)), "create: apply writes the merge"
            assert (d.phase, d.base) == ("established", c.detail), "create: apply takes the head"
        if c.local.tags is None:
            assert d.local.tags is None, "create: apply keeps an omitted tags property omitted"
    else:
        assert d.local == c.local, "create: only a save or an apply changes the local copy"
    if c.frozen and d.frozen:
        assert (d.frozen, d.rid) == (c.frozen, c.rid), "create: the frozen create and its ID never change"
    new = [m for m in v.wire if m not in w.wire and m.kind in REQUESTS]
    for msg in new:
        assert msg.uid == c.uid and msg.token > c.serial, "create: each request gets a fresh token"
        if msg.kind == "create":
            assert msg.data == (c.frozen or c.local), "create: a resend is the frozen create"
            assert not msg.data.parent or w.parent_known, "create: a child waits for its parent"
            assert msg.rid not in w.abandoned, "create: a given-up ID is never sent again"
            assert not w.taken, "create: once the ID is shown in use, nothing creates it again"
        else:
            assert w.taken, "create: read or ask only once the ID was shown in use"
        if msg.kind == "lookup":
            assert msg.rid in w.abandoned, "create: ask only about a given-up ID"
            assert w.headed, "Rule 9: the head is read before any lookup"
            assert w.evidence, "N1: a lookup is asked only once an echoed 412 showed the ID in use"
    if w.dead:
        # A lookup asks about a request ID, not the node: rule 9 still settles given-up IDs.
        assert all(m.kind == "lookup" for m in new), "create: no request is sent to a dead ID"
    sent = [rid for rid, _ in v.requests]
    assert len(sent) == len(set(sent)), "create: an ID is never sent with two different creates"
    if event == "resume":
        assert d.sends == 0, "create: a resume resets the count"
    assert v.spent <= ATTEMPT_BUDGET, "create: the budget bounds requests between resumes"
    if d.frozen and d.phase in ("checking", "fetching", "looking", "stalled"):
        assert d.unresolved == v.unsure, \
            "create: unresolved exactly when a create is unsettled on the wire, or a restart lost what was known"
    if event == "restart/timeout":
        assert d.unresolved or not c.frozen, "create: a restart marks a frozen create unresolved"
    if d.phase == "stalled":
        assert d.result in ("budget", "401"), "create: a stall records why"
    if event.split()[0] in ("serve", "busy", "crash", "late", "denied") and (w.server.node or w.server.reserved):
        assert v.server.node == w.server.node  # Replays cannot change any occupied slot.
    msg = None
    if event.startswith("deliver"):
        msg = next(m for m in w.wire if event == f"deliver {m.token}")
    acted = msg is not None and msg.token == c.live
    if msg and not acted:
        assert c == d, "create: a retired token's answer changes nothing"
    if acted and msg.kind == "401":
        assert (d.phase, d.result, d.frozen) == ("stalled", "401", c.frozen), "create: a 401 stalls, frozen"
    if acted and msg.kind in FAULTS and c.phase != "creating":
        assert (d.phase, d.frozen) == (c.phase, c.frozen), "create: a faulted read is read again"
    if acted and msg.kind in REFUSED and c.phase == "creating":
        assert d.error == msg.kind and not d.frozen, "create: a refusal is recorded and retires the create"
        if msg.echo:
            # What could still land is given up, so its fate can be asked.
            out = any(m.kind == "create" and m.rid == c.rid for m in v.wire) or v.maker == c.rid
            assert not out or c.rid in {rid for rid, _ in d.given_up}, \
                "create: a refused create that may still land is given up"
    if v.server.reserved and not w.server.reserved and w.server.node is not None:
        gone, last = v.server.node, v.server.older[-1]
        assert (gone.state, last.state, gone.revision) == ("purged", "trashed", last.revision + 1), \
            "create: only a trashed node is purged, at its revision + 1"
    # Slice 10's properties, named as in the server's plan.
    replies = [m for m in v.wire if m not in w.wire and m.kind not in REQUESTS]
    if replies and replies[0].kind in ("400", "409", "412", "413"):
        assert v.server.stamps == w.server.stamps, "Rule 2: a refusal stores nothing"
    made = [rid for rid, r in v.server.stamps]
    assert len(made) == len(set(made)) and all(rid == v.maker for rid in made), \
        "S1: an ID is kept on the one change it made"
    if acted and msg.kind in ("found", "unknown"):
        assert msg.token in w.asked, "N1: a lookup answer is used only if it was asked after the evidence"
    if event.startswith("deliver") and (d.outcome != c.outcome and d.outcome is not None or beliefs(w, c, d)):
        if beliefs(w, c, d):
            assert msg.echo, "S5: a refusal, a 412 or a not-so-far is final only with the echo"
        if {rid for rid, _ in c.given_up} - {rid for rid, _ in d.given_up}:
            assert w.taken or msg.kind in ("201", "replay", "found"), \
                "Rule 9: a given-up ID is settled as never only once the node was shown to exist"
        if d.outcome != c.outcome and d.outcome[1] is not None:
            assert v.maker == d.outcome[0], "S2: a final belief is true"
    assert v.maker is None or v.maker not in v.never, "S2: an ID believed never to land never does"
    if d.phase == "review" and c.phase != "review" and v.server.modern:
        assert d.result.reason in MERGE_REVIEWS + ("identity", "fields"), \
            "create: with the echo, a review is only a merge conflict, a changed field, or not ours"
    if acted and c.phase in LIVE and msg.kind not in ("401",) + FAULTS:
        check_decision(w, v, msg)
    if d.phase == "established":
        assert d.base is not None, "create: established has a base"
    if d.base is not None:
        held = v.server.stored(d.base.revision)
        assert held and doc(held.payload) == doc(d.base.payload), \
            "create: a recorded base is content the server held"
    if d.phase == "refused":
        assert (d.refused and replace(d.local, tags=None) == replace(d.refused, tags=None)
                and set(d.local.tags or ()) == set(d.refused.tags or ())), \
            "create: refused holds only while the latest save is the refused create"
    if d.phase in ("review", "handoff"):
        assert d.local and d.live is None and d.frozen, "create: review and handoff keep the frozen create"


CODES = {"412": (412, "precondition_failed"), "400": (400, "invalid_request"), "409": (409, "invalid_parent"),
         "413": (413, "payload_too_large"), "404": (404, "not_found"), "norev": (404, "not_found"),
         "unknown": (404, "unknown_request"), "401": (401, "unauthorized"), "503": (503, "unavailable"),
         "500": (500, "internal"), "504": (504, "timeout"), "201": (201, None)}


def answer(msg):
    """An answer as the wire carries it: status, code, replayed, echo, the item's revision."""
    status, code = CODES.get(msg.kind, (200, None))
    revision = (msg.data[0] if msg.kind in ("replay", "found")
                else msg.data.revision if msg.kind in ("201", "read", "rev") else None)
    return {"status": status, "code": code, "replayed": msg.kind == "replay", "echo": msg.echo,
            "revision": revision}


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
    return upload["World"](client=client, history=(base,), seen=frozenset({base.revision}))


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

    # A lost 201: the same create again is replayed, and the node is ours.
    w = trace(*start, "serve 1", "drop 1", "disconnect", "save B", "restart/timeout",
              "connect", "dispatch", "serve 2", "deliver 2")
    assert w.client.base == Node(Payload()) and w.client.local.body == "B"
    check_upload_handoff(w.client)

    w = trace(*start, "restart/timeout", "dispatch", "serve 2", "deliver 2", "serve 1", "deliver 1")
    assert w.server.node.revision == 1 and w.client.base == w.server.node

    # A lost 201 and a peer edit: revision 1 is ours, so the edit merges (O2).
    w = trace(*start, "serve 1", "peer edit", "drop 1", "restart/timeout", "save B", "dispatch",
              "serve 2", "deliver 2", "dispatch", "serve 3", "deliver 3",
              "dispatch", "serve 4", "deliver 4")
    assert (w.client.phase, w.client.result) == ("review", Review("prose"))

    # The first create answered 412 with the echo: the node is not ours.
    for seed in (Server(reserved=True), Server(node=Node(Payload())), Server(node=Node(Payload(title="Other")))):
        w = trace(*start, "serve 1", "deliver 1", server=seed)
        assert (w.client.phase, w.client.result) == ("review", Review("identity"))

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
            verb = "serve" if msg.kind in REQUESTS else "deliver"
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
OLD = tuple(replace(s, modern=False) for s in SEEDS)


def explore(depth, bounds, seeds=None):
    DECISIONS.clear()
    REVIEWS.clear()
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
    return len(paths), transitions, reached, Counter(DECISIONS), Counter(REVIEWS)


MIDFLIGHT_DEPTH = 6
PHASES = {"empty", "queued", "stalled", "established", "merging", "review", "handoff", "refused"} | set(LIVE)
# A child refused for its parent while a copy may land, then saved again: before
# the folder is made, after the copy made the node, and once the new create's
# 412 is answered; and, on a server without the ID, a lost 201. Built when
# explored, not on import, so a broken check fails the exploration, not every importer.
REFUSED_CHILD = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                 "serve 2", "deliver 2", "save B")
MIDFLIGHT = ((REFUSED_CHILD, Server(parent_valid=False)),
             (REFUSED_CHILD + ("folder made", "serve 1"), Server(parent_valid=False)),
             (REFUSED_CHILD + ("folder made", "serve 1", "dispatch", "serve 3", "deliver 3"), Server(parent_valid=False)),
             (("capture", "connect", "dispatch", "serve 1", "drop 1", "restart/timeout"), Server(modern=False)))


def midflight_seeds():
    return [trace(*events, server=server) for events, server in MIDFLIGHT]


def old_seeds():
    return [World(server=s) for s in OLD]


EXPLORATIONS = (("with the ID, every peer action, refusal and fault", 7, FULL, PHASES, None),
                ("without the ID, every peer action, refusal and fault", 7, FULL,
                 PHASES - {"fetching", "looking", "merging"}, old_seeds),
                ("mid-flight, a refused child saved again, two peer actions and every fault", MIDFLIGHT_DEPTH,
                 Bounds(peers=2), PHASES - {"empty"}, midflight_seeds))


def summary(counter):
    kinds = sorted({k for k, _ in counter})
    return "; ".join(f"{k}: " + ", ".join(f"{n:,} {what}" for (s, what), n in sorted(counter.items()) if s == k)
                     for k in kinds) or "none"


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are enabled.")
    scenarios()
    print("Offline capture, replay, conflict, identity, refusal and parent scenarios passed.")
    for label, depth, bounds, expected, seeds in EXPLORATIONS:
        states, transitions, reached, decisions, reviews = explore(depth, bounds, seeds)
        assert reached == expected, f"{label}: reached {sorted(reached)}"
        print(f"{label[0].upper() + label[1:]}, depth {depth}: {states:,} states, {transitions:,} transitions; "
              f"FIFO recovery passed.")
        print(f"  Decisions, each as the oracle says: {summary(decisions)}.")
        print(f"  Reviews by reason: {summary(reviews)}.")
    print(f"Bounds: {len(SEEDS)} initial server configurations, each with the ID and without, with "
          f"{FULL.peers} peer action to depth {EXPLORATIONS[0][1]}; {len(MIDFLIGHT)} mid-flight seeds with "
          f"2 peer actions to depth {MIDFLIGHT_DEPTH}; recovery settles in fewer than {RECOVERY_BOUND} steps "
          f"from every state. Attempt budget {ATTEMPT_BUDGET} requests between resumes; at most {WIRE} "
          f"requests on the wire.")
