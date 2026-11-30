"""Executable design model for one existing Note. Run with Python 3.10+.

Slice 0c: definite refusals, the true merge base, lifecycle and parent in the
version, agreement on the fields sent, an attempt budget over every request,
faulted reads, 401, an apply step, and an oracle that knows which revision
each of the client's requests created.
"""

from collections import Counter, deque
from dataclasses import dataclass, replace
from typing import NamedTuple
from tag_model import (UNVERIFIED, Content, Review, effective_tags, preview, reconcile,
                       same_raw, server_tags)


class Version(NamedTuple):
    revision: int
    text: str
    tags: tuple | None = ()
    state: str = "active"      # active, archived or trashed
    parent: str | None = None
    title: str = "Note"


class Doc(NamedTuple):
    """What a merge decides: the prose, the tags and the title."""
    text: str
    tags: tuple | None
    title: str


INITIAL = Version(7, "original", ("work",))
FOLDER = "019ae000-0000-7000-8000-0000000000f0"  # where a peer moves the node
HOME = "019ae000-0000-7000-8000-0000000000e0"    # a parent the base starts under, in one seed
EMOJI = ("❤️",)   # U+2764 U+FE0F: a tag the server refuses (400)
HUGE = "huge"    # stands for a body over 1 MiB (413)
KIND = "kind"    # stands for a replace that names another kind (409 kind_fixed)

# What an answer proves. The pin's order of checks is in note-upload.md.
REFUSED = ("400", "404", "409", "413")  # the write was not applied, and resending cannot help
RETRY = "503"                           # refused before the job ran: not applied, send again
UNKNOWN = ("500", "504")                # may have committed: read before sending again
FAULTS = ("503", "500", "504")          # a read that failed: read again
ATTEMPT_BUDGET = 4                      # requests for one frozen attempt before it stalls
WIRE = 2                                # requests on the wire, at most, when sending one

READS = {"get": "checking", "confirm": "confirming", "getrev": "probing"}
AGAIN = {phase: kind for kind, phase in READS.items()}
LIVE = ("waiting",) + tuple(READS.values())  # a request of the attempt is outstanding
OPEN = LIVE + ("stalled",)                   # the phases that hold a frozen attempt
ENDS = ("clean", "refused", "review", "handoff")


def doc(v):
    return Doc(v.text, v.tags, v.title)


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


@dataclass(frozen=True)
class Attempt:
    generation: int
    text: str
    expected: int
    tags: tuple | None = INITIAL.tags
    title: str = INITIAL.title
    canonical: tuple | str | None = None

    def __post_init__(self):
        object.__setattr__(self, "canonical", preview(self.tags))


class Message(NamedTuple):
    kind: str
    token: int
    data: Attempt | Version | int | None = None


@dataclass(frozen=True)
class Client:
    local: str = INITIAL.text
    tags: tuple | None = INITIAL.tags
    title: str = INITIAL.title
    generation: int = 0
    base: Version = INITIAL           # in merging, review and handoff: the true base
    attempt: Attempt | None = None
    phase: str = "idle"
    token: int = 0
    conflict: Version | None = None   # the head a recovery decides against
    tag_ack: tuple | None = None
    sends: int = 0                    # requests for the frozen attempt, for the budget
    unresolved: bool = False          # a send of the attempt may have landed
    refused: Attempt | None = None    # the retired request a new save must differ from
    error: str | None = None          # durable: the last refusal, until the next freeze
    result: Doc | Review | str | None = None  # the merge, the review, or why it stalled
    other: Version | None = None      # an unprovable review's second candidate base

    @property
    def state(self):
        if self.phase == "idle":
            agree = (self.local == self.base.text and self.title == self.base.title
                     and self.base.tags is not None
                     and effective_tags(self.tags, self.base.tags, self.tag_ack) == self.base.tags)
            return "clean" if agree else "pending"
        return self.phase

    def doc(self):
        return Doc(self.local, self.tags, self.title)

    def save(self, text):
        return replace(self, local=text, generation=self.generation + 1).after_save()

    def save_title(self, title):
        return replace(self, title=title, generation=self.generation + 1).after_save()

    def save_tags(self, tags):
        ack = self.tag_ack if same_raw(tags, self.tags) else None
        return replace(self, tags=tags, generation=self.generation + 1, tag_ack=ack).after_save()

    def after_save(self):
        """A refusal blocks only its own content: a save that differs frees the node."""
        if self.phase == "refused" and not self.holds(self.refused):
            return replace(self, phase="idle", refused=None)
        return self

    def holds(self, attempt):
        return (self.local == attempt.text and self.title == attempt.title
                and same_raw(self.tags, attempt.tags))

    def same_life(self, version):
        return (version.state, version.parent) == (self.base.state, self.base.parent)

    def canonical_write(self, generation):
        if (generation == self.generation and self.tag_ack is not None
                and same_raw(self.tags, self.tag_ack[0])):
            return replace(self, tags=self.tag_ack[1], tag_ack=None)
        return self

    def retire(self, **changes):
        return replace(self, attempt=None, sends=0, **changes)

    def record(self, **changes):
        """Merging, review and handoff keep the attempt, the head and the true base."""
        return replace(self, sends=0, **changes)

    def issue(self, kind):
        if self.attempt is not None and self.sends >= ATTEMPT_BUDGET:
            return replace(self, phase="stalled", result="budget"), None
        token, sends = self.token + 1, self.sends + 1 if self.attempt else 1
        if kind in READS:
            wire = "getrev" if kind == "getrev" else "get"
            data = self.attempt.expected + 1 if kind == "getrev" else None
            return (replace(self, phase=READS[kind], token=token, sends=sends, result=None),
                    Message(wire, token, data))
        attempt = self.attempt or Attempt(self.generation, self.local, self.base.revision, self.tags, self.title)
        error = self.error if self.attempt else None
        unresolved = self.unresolved if self.attempt else False
        return (replace(self, phase="waiting", token=token, attempt=attempt, sends=sends, error=error,
                        result=None, unresolved=unresolved),
                Message(kind, token, attempt))

    def recover(self):
        """Timeout or restart: a send still awaiting its answer is now unresolved."""
        return replace(self, unresolved=self.unresolved or self.phase == "waiting").issue("get")

    def resume(self):
        return replace(self, sends=0).issue("get")

    def retry(self):
        """A user command: freeze a new request from the latest save."""
        return replace(self, phase="idle", refused=None).issue("put")

    def receive(self, msg):
        if self.attempt is None or msg.token != self.token or self.phase not in LIVE:
            return self, None
        if msg.kind == "401":
            # Not applied. Authentication is slice 0f; resume reads first.
            return replace(self, phase="stalled", result="401"), None
        if self.phase != "waiting" and msg.kind in FAULTS:
            return self.issue(AGAIN[self.phase])
        if msg.kind in REFUSED:
            return self.refuse(msg.kind), None
        if msg.kind == RETRY:
            return self.issue("put")
        if msg.kind == "stale" or msg.kind in UNKNOWN:
            # A 412 says this send was not applied; a 500 or 504 leaves it unresolved.
            return replace(self, unresolved=self.unresolved or msg.kind in UNKNOWN).issue("get")
        if msg.kind == "rev":
            return self.settle(msg.data), None
        if msg.kind == "norev":
            # No copy: a state change, a move or a tag command took expected + 1,
            # or the node was purged since. A head read that still finds it tells.
            return self.issue("confirm")
        if self.phase == "confirming":
            # A purge is final, so any head proves the 404 meant no copy at e+1.
            return replace(self, conflict=msg.data).settle(None), None
        if msg.kind == "read" and msg.data.revision == self.attempt.expected:
            return self.issue("put")
        if msg.kind == "read" and not self.unresolved:
            # Every send was answered "not applied": the write did not land.
            return replace(self, conflict=msg.data).settle(None), None
        agrees = (msg.data.text == self.attempt.text and msg.data.title == self.attempt.title
                  and (self.attempt.tags is None and msg.data.tags == self.base.tags
                       or self.attempt.canonical == msg.data.tags))
        settles = msg.data.revision == self.attempt.expected + 1 or self.holds(self.attempt)
        if msg.kind == "ok" or agrees and settles and self.same_life(msg.data):
            ack = ((self.attempt.tags, msg.data.tags)
                   if self.attempt.tags is not None and self.attempt.tags != msg.data.tags else None)
            if not same_raw(self.tags, self.attempt.tags):
                ack = None
            return replace(self, phase="idle", base=msg.data, sends=0, attempt=None, tag_ack=ack), None
        client, probe = self.issue("getrev")
        return replace(client, conflict=msg.data), probe

    def refuse(self, code):
        held = self.holds(self.attempt)
        return self.retire(phase="refused" if held else "idle", refused=self.attempt if held else None,
                           error=code, conflict=None)

    def settle(self, copy):
        """The copy at expected + 1, or None for a confirmed 404: did our write land?"""
        a, head = self.attempt, self.conflict
        # A copy keeps no state or parent: ours would have the base's.
        ours = copy and self.base._replace(revision=copy.revision, text=copy.text, tags=copy.tags,
                                           title=copy.title)
        same = copy is not None and copy.text == a.text and copy.title == a.title
        # Ours or a peer's cannot be proved: the record carries both bases.
        unprovable = same and a.tags is not None and a.canonical == UNVERIFIED
        # Omitted tags are kept by the server, so our own copy has the base's.
        landed = same and (a.tags is None and copy.tags == self.base.tags or a.canonical == copy.tags)
        base = ours if landed or unprovable else self.base
        other = self.base if unprovable else None
        if not self.same_life(head):
            return self.record(phase="handoff", base=base, other=other)
        if unprovable:
            return self.record(phase="review", base=base, other=other, result=Review("unavailable"))
        return self.decide(base, head)

    def decide(self, base, head):
        merged = merge(base, self.doc(), head, self.tag_ack)
        if isinstance(merged, Review):
            return self.record(phase="review", base=base, result=merged)
        kept = Content(self.local, effective_tags(self.tags, head.tags, self.tag_ack))
        if merged == Doc(kept.text, kept.tags, self.title):
            return self.retire(phase="idle", base=head, conflict=None)
        return self.record(phase="merging", base=base, result=merged)

    def apply(self):
        """Write the merge into the file and take the head as the base. A save
        since Decide is merged again against the recorded true base and head."""
        head = self.conflict
        merged = merge(self.base, self.doc(), head, self.tag_ack)
        if isinstance(merged, Review):
            return replace(self, phase="review", result=merged)
        tags = None if self.tags is None else merged.tags
        return replace(self, phase="idle", local=merged.text, title=merged.title, tags=tags,
                       generation=self.generation + 1, base=head, conflict=None, result=None,
                       tag_ack=None, attempt=None)


def serve(history, msg, bare=frozenset(), purged=False, fault=None):
    """Independent server. The key comes first (401); then body checks (400,
    413); in the job, 404, the revision (412), then the state (409)."""
    head = history[-1]
    if fault in ("401", "503", "500") or (fault == "504" and msg.kind != "put"):
        return history, Message(fault, msg.token)
    if msg.kind == "get":
        return history, Message("404", msg.token) if purged else Message("read", msg.token, head)
    if msg.kind == "getrev":
        if purged or msg.data > head.revision or msg.data in bare:
            return history, Message("norev", msg.token)
        copy = history[msg.data - history[0].revision]
        return history, Message("rev", msg.token, Version(copy.revision, copy.text, copy.tags,
                                                          title=copy.title))
    if msg.data.tags is not None and EMOJI[0] in msg.data.tags:
        return history, Message("400", msg.token)
    if msg.data.text == HUGE:
        return history, Message("413", msg.token)
    if purged:
        return history, Message("404", msg.token)
    if msg.data.expected != head.revision:
        return history, Message("stale", msg.token)
    if head.state == "trashed" or msg.data.text == KIND:
        return history, Message("409", msg.token)
    head = head._replace(revision=head.revision + 1, text=msg.data.text, title=msg.data.title,
                         tags=server_tags(msg.data.tags, head.tags))
    return history + (head,), Message("504" if fault == "504" else "ok", msg.token, head)


@dataclass(frozen=True)
class Bounds:
    peers: int = 1          # peer actions on the server
    faults: bool = True     # 401, 503, 500 and 504 answers to any request
    refusable: bool = True  # local saves the server refuses: EMOJI (400), HUGE (413), KIND (409)
    edits: bool = True      # local saves at all


FULL = Bounds()
DRAIN = Bounds(peers=0, faults=False, refusable=False, edits=False)


@dataclass(frozen=True)
class World:
    client: Client = Client()
    history: tuple = (INITIAL,)
    wire: tuple = ()
    peers: int = 0
    bare: frozenset = frozenset()     # revisions that kept no copy: state, move, tag command
    purged: bool = False
    sent: tuple = ()                  # ghost: every frozen request sent, in order
    landed: frozenset = frozenset()   # ghost: (revision, request) for each write the server applied
    spent: int = 0                    # ghost: requests for the current attempt since its freeze or resume
    unsure: bool = False              # ghost: a send of the current attempt went unanswered, 500 or 504


def enqueue(wire, effect):
    return wire if effect is None else wire + (effect,)


def post(w, client, effect, wire, unsure=None):
    """Set the client and send its effect. The ghosts log each write sent and
    count the requests made for the current attempt."""
    sent, spent = w.sent, w.spent
    fresh = client.attempt is not None and client.attempt != w.client.attempt
    if fresh:
        spent, unsure = 0, False
    if effect is not None:
        spent += 1
        if effect.kind == "put" and effect.data not in sent:
            sent += (effect.data,)
    return replace(w, client=client, wire=enqueue(wire, effect), sent=sent, spent=spent,
                   unsure=w.unsure if unsure is None else unsure)


TEXTS = ("A", "B", INITIAL.text)
TITLES = (INITIAL.title, "Mine")
TAGS = {"tags clear": (), "tags home": ("Work Space",), "tags future": ("Server Future",),
        "tags omit": None, "tags emoji": EMOJI}
SERVES = (("serve", None), ("busy", "503"), ("crash", "500"), ("late", "504"), ("denied", "401"))


def peer(w, label, version, copy=True):
    bare = w.bare if copy else w.bare | {version.revision}
    return label, replace(w, history=w.history + (version,), peers=w.peers + 1, bare=bare)


def peer_actions(w):
    """Another device's actions: content writes keep a copy; the rest do not.
    Some write the client's own values: the same prose, title and tags."""
    head = w.history[-1]
    up = head._replace(revision=head.revision + 1)
    if head.state != "trashed":
        yield peer(w, "peer A", up._replace(text="A"))
        yield peer(w, "peer peer", up._replace(text="peer"))
        yield peer(w, "peer tags", up._replace(tags=("office",)))
        yield peer(w, "peer tags home", up._replace(tags=("work-space",)))
        yield peer(w, "peer tags clear", up._replace(tags=()))
        yield peer(w, "peer title", up._replace(title="Theirs"))
        yield peer(w, "peer title Mine", up._replace(title="Mine"))
        yield peer(w, "peer revert", up._replace(text=INITIAL.text))
        yield peer(w, "peer restore", up._replace(text=INITIAL.text, tags=INITIAL.tags, title=INITIAL.title))
        yield peer(w, "peer trash", up._replace(state="trashed"), copy=False)
        yield peer(w, "peer move", up._replace(parent=FOLDER), copy=False)
    if head.tags and "work" in head.tags:
        renamed = tuple(sorted(set(head.tags) - {"work"} | {"office"}))
        yield peer(w, "peer retag", up._replace(tags=renamed), copy=False)
    yield "peer purge", replace(w, peers=w.peers + 1, purged=True)


def edges(w, bounds=FULL):
    """Requests and replies may be dropped. Server execution and delivery are separate."""
    c = w.client
    for value in (TEXTS + ((HUGE, KIND) if bounds.refusable else ())) * bounds.edits:
        if c.local != value:
            yield "save " + value, replace(w, client=c.save(value))
    for value in TITLES * bounds.edits:
        if c.title != value:
            yield "title " + value, replace(w, client=c.save_title(value))
    for label, tags in TAGS.items():
        if c.tags != tags and bounds.edits and (bounds.refusable or tags != EMOJI):
            yield label, replace(w, client=c.save_tags(tags))
    if w.peers < bounds.peers and not w.purged:
        yield from peer_actions(w)
    if c.phase == "merging":
        yield "apply", replace(w, client=c.apply())
    if len(w.wire) < WIRE:
        if c.state == "pending":
            yield "dispatch", post(w, *c.issue("put"), w.wire)
        if c.phase in LIVE:
            # Restart and timeout retain the same durable data. Start a fresh
            # read; a request queued before the restart can still commit.
            unsure = w.unsure or c.phase == "waiting"
            yield "recover", post(w, *c.recover(), w.wire, unsure)
        if c.phase == "stalled":
            yield "resume", post(replace(w, spent=0), *c.resume(), w.wire)
        if c.phase == "refused":
            yield "retry", post(w, *c.retry(), w.wire)
    for i, msg in enumerate(w.wire):
        rest = w.wire[:i] + w.wire[i + 1:]
        yield f"drop {msg.token}", replace(w, wire=rest)
        if msg.kind in ("put", "get", "getrev"):
            for verb, fault in SERVES[:1 + 4 * bounds.faults]:
                history, reply = serve(w.history, msg, w.bare, w.purged, fault)
                landed = (w.landed | {(history[-1].revision, msg.data)}
                          if len(history) > len(w.history) else w.landed)
                yield f"{verb} {msg.token}", replace(w, history=history, landed=landed,
                                                     wire=enqueue(rest, reply))
        else:
            current = msg.token == c.token and c.phase == "waiting"
            unsure = w.unsure or (current and msg.kind in ("500", "504"))
            yield f"deliver {msg.token}", post(w, *c.receive(msg), rest, unsure)


def step(w, event, bounds=FULL):
    for name, after in edges(w, bounds):
        if name == event:
            check(w, name, after)
            return after
    raise AssertionError(f"Unavailable event {event} in {w}")


def at(w, revision):
    return w.history[revision - w.history[0].revision]


def lands(w, msg):
    """Whether a PUT still on the wire could yet be applied."""
    a, head = msg.data, w.history[-1]
    return (not w.purged and a.expected == head.revision and head.state != "trashed"
            and a.text not in (HUGE, KIND) and not (a.tags and EMOJI[0] in a.tags))


def oracle_bases(w, a, head):
    """Ground truth, not content: the revision one of the client's requests
    created after expected (only expected + 1 can be), else expected itself.
    One exception no client can tell apart, and only while a send of the
    attempt is unresolved: a kept copy at exactly expected + 1 whose sent
    fields equal the attempt, and whose unsent fields are what our write
    would have kept (revision expected's), may be taken as ours."""
    e = a.expected
    ours = [at(w, r) for r, _ in w.landed if e < r <= head.revision]
    bases = [ours[0] if ours else at(w, e)]
    if w.unsure and e + 1 <= head.revision and e + 1 not in w.bare:
        copy = at(w, e + 1)
        tags = at(w, e).tags if a.tags is None else server_tags(a.tags)
        if (copy.text, copy.title, copy.tags) == (a.text, a.title, tags):
            bases.append(copy)
    return bases


def life(version):
    return version.state, version.parent


def agreed(attempt, version, base):
    return ((version.text, version.title) == (attempt.text, attempt.title)
            and (version.tags == base.tags if attempt.tags is None else attempt.canonical == version.tags))


def held(c, attempt):
    return ((c.local, c.title) == (attempt.text, attempt.title) and (c.tags is None) == (attempt.tags is None)
            and set(c.tags or ()) == set(attempt.tags or ()))


def merged_decision(c, msg):
    """Whether this answer was decided by merging on a base (not adopted):
    the end of a probe, any confirming read, or a read when every send was
    refused."""
    return c.phase in ("probing", "confirming") or (msg.kind == "read" and not c.unresolved)


def decided_head(c, msg):
    return c.conflict if c.phase == "probing" else msg.data


DECISIONS = Counter()


def check_decision(w, v, msg):
    """Precision: a recovery ends where the server's history says it should."""
    c, d = w.client, v.client
    a = c.attempt
    if d.phase in OPEN:
        if d.phase == "probing" and msg.kind == "read":
            head = msg.data
            assert w.unsure, "upload: probe only while a send is unresolved"
            assert head.revision > a.expected, "upload: probe only past the expected revision"
            assert not (agreed(a, head, c.base) and (head.revision == a.expected + 1 or held(c, a))
                        and life(head) == life(c.base)), "upload: probe only when the head does not settle it"
        if d.phase == "probing":
            assert c.phase == "checking", "upload: one revision read per recovery, from a head read"
        return
    assert msg.kind != "norev", "upload: a revision 404 ends nothing until a head read confirms the node"
    head = decided_head(c, msg)
    if d.error is not None and d.error != c.error or d.phase == "refused":
        DECISIONS["refused"] += 1
        assert msg.kind == "404" and v.purged, "upload: a read refuses only a purged node"
        return
    bases = oracle_bases(v, a, head)
    outcomes = [(b, merge(doc(b), c.doc(), doc(head), c.tag_ack)) for b in bases]
    if d.phase != "idle":
        assert (d.conflict, d.attempt) == (head, a), "upload: a record carries the head and the attempt"
    if d.phase == "handoff":
        DECISIONS["handoff"] += 1
        assert life(head) != life(c.base), "upload: hand off only for a lifecycle or parent change"
        if d.other:
            assert doc(bases[0]) in (doc(d.base), doc(d.other)), "upload: a handoff carries the true base"
        else:
            assert any(doc(b) == doc(d.base) for b in bases), "upload: a handoff carries the true base"
        assert d.local == c.local, "upload: a handoff carries the latest save"
        return
    assert life(head) == life(c.base), "upload: adopt or merge only within one lifecycle"
    kept = Doc(c.local, effective_tags(c.tags, head.tags, c.tag_ack), c.title)
    if d.phase == "idle":
        DECISIONS["rebase" if merged_decision(c, msg) else "adopt"] += 1
        got = Doc(d.local, effective_tags(d.tags, d.base.tags, d.tag_ack), d.title)
        assert d.base == head and any(m == got for _, m in outcomes), \
            f"upload: kept the local save where the history merges to {outcomes}"
    elif d.phase == "merging":
        DECISIONS["merging"] += 1
        assert d.result != kept, "upload: merging changes the file"
        assert any(m == d.result and doc(b) == doc(d.base) for b, m in outcomes), \
            f"upload: merged to {d.result} on {d.base} where the history merges to {outcomes}"
    else:
        assert d.phase == "review", "upload: a recovery decides"
        DECISIONS["review"] += 1
        if d.result == Review("unavailable"):
            assert a.canonical == UNVERIFIED and msg.kind == "rev", "upload: unprovable only for unprovable tags"
            assert d.other and doc(bases[0]) in (doc(d.base), doc(d.other)), \
                "upload: an unprovable review carries the true base among its candidates"
        else:
            assert any(isinstance(m, Review) and doc(b) == doc(d.base) for b, m in outcomes), \
                f"upload: review on {d.base} where the history merges to {outcomes}"


def check(before, event, after):
    """Independent safety and precision checks on every explored transition."""
    c, d = before.client, after.client
    if event.startswith("save "):
        assert d.local == event[5:] and d.generation == c.generation + 1, "upload: a save is recorded"
        assert d.attempt == c.attempt, "upload: a save keeps the frozen attempt"
    elif event.startswith("title "):
        assert d.title == event[6:] and d.generation == c.generation + 1, "upload: a title save is recorded"
        assert d.attempt == c.attempt, "upload: a save keeps the frozen attempt"
    elif event.startswith("tags "):
        assert d.tags == TAGS[event] and d.generation == c.generation + 1, "upload: saved tag edit survives"
        assert d.local == c.local and d.attempt == c.attempt, "upload: tag save keeps frozen attempt"
    elif event == "apply":
        # The oracle's merge, from the record's attempt and head and the latest save.
        merges = [merge(doc(b), c.doc(), doc(c.conflict), c.tag_ack)
                  for b in oracle_bases(after, c.attempt, c.conflict)]
        if d.phase == "review":
            assert any(isinstance(m, Review) for m in merges) and d.doc() == c.doc(), \
                "upload: an apply reviews only a conflict"
        else:
            assert any(not isinstance(m, Review) and (d.local, d.title) == (m.text, m.title)
                       and (c.tags is None or d.tags == m.tags) for m in merges), "upload: apply writes the merge"
            assert d.base == c.conflict and d.generation == c.generation + 1, "upload: apply takes the head"
        if c.tags is None:
            assert d.tags is None, "upload: apply keeps an omitted tags property omitted"
    else:
        assert (d.local, d.title, d.generation) == (c.local, c.title, c.generation), \
            "upload: only a save or an apply changes the local copy"
        assert d.tags == c.tags, "upload: response cannot overwrite saved tags"
    assert d.base in after.history and d.base.revision >= c.base.revision, \
        "upload: the base is a server revision and never moves back"
    assert d.base.state != "trashed", "upload: a trashed head is never a base"
    msg = None
    if event.startswith("deliver "):
        msg = next(m for m in before.wire if m.token == int(event.split()[1]))
    if d.base != c.base and event != "apply":
        assert c.attempt and msg, "upload: only a write's outcome moves the base"
        if d.phase == "idle" and not merged_decision(c, msg):
            assert d.base == msg.data and d.base.text == c.attempt.text, "upload: base is the observed response"
            if msg.kind == "read" and c.attempt.tags is not None:
                assert c.attempt.canonical == d.base.tags, "upload: recovery agrees on tags"
        elif d.phase == "idle":
            assert d.base == decided_head(c, msg), "upload: a rebase takes the head"
        else:
            assert d.base.revision == c.attempt.expected + 1, "upload: a recorded true base is our copy"
    if msg and (msg.token != c.token or c.phase not in LIVE):
        assert d == c, "upload: a retired token's answer changes nothing"
    if c.attempt and d.attempt:
        assert d.attempt == c.attempt, "upload: the frozen attempt never changes"
    assert (d.attempt is not None) == (d.phase in OPEN + ("handoff", "merging", "review")), \
        "upload: an attempt is held while open and kept in a record"
    if d.phase in OPEN:
        assert d.unresolved == after.unsure, "upload: unresolved exactly when a send went unanswered, 500 or 504"
    assert after.spent <= ATTEMPT_BUDGET, "upload: the budget bounds requests between resumes"
    if msg and msg.token == c.token and c.phase in LIVE and msg.kind == "401":
        assert (d.phase, d.result, d.attempt) == ("stalled", "401", c.attempt), "upload: a 401 stalls, frozen"
    if d.phase == "stalled":
        assert d.result in ("budget", "401"), "upload: a stall records why"
        if d.result == "401" and c.phase != "stalled":
            assert msg and msg.kind == "401", "upload: only a 401 stalls for authentication"
    if d.phase == "refused":
        assert d.refused and held(d, d.refused), \
            "upload: refused holds only while the latest save is the refused request"
    for m in after.wire:
        if m.kind == "put" and m not in before.wire:
            assert at(after, m.data.expected).state != "trashed", "upload: never PUT to a trashed base"
    if msg and c.phase in READS.values() and msg.kind in FAULTS + ("401",):
        assert all(m.kind != "put" for m in after.wire if m not in before.wire), \
            "upload: a faulted read is read again, never a PUT"
    if d.error is not None and d.error != c.error:
        assert msg and msg.kind == d.error, "upload: an error is recorded only from its answer"
        # A 404 is a purge: an earlier send of the attempt may have landed first.
        assert all(a != c.attempt for _, a in after.landed) or (d.error == "404" and after.purged), \
            "upload: a refused request was not applied"
        assert not any(m.kind == "put" and m.data == c.attempt and lands(after, m)
                       for m in after.wire), "upload: a refused request cannot land later"
    if d.state == "clean" and not after.peers:
        assert after.history[-1].text == d.local, "upload: clean means the server holds the local prose"
        assert effective_tags(d.tags, d.base.tags, d.tag_ack) == after.history[-1].tags, "upload: clean includes tags"
    if d.state == "clean":
        # A delayed local request must no longer be able to change the head.
        assert all(m.kind != "put" or not lands(after, m) for m in after.wire), \
            "upload: in clean, no PUT on the wire can still land"
    if msg and msg.token == c.token and c.phase in READS.values() and msg.kind not in FAULTS + ("401",):
        check_decision(before, after, msg)


def trace(*events, start=None):
    w = start or World()
    for event in events:
        w = step(w, event)
    return w


RECOVERY_BOUND = 32


def scenarios():
    start = ("save A", "dispatch")
    w = trace(*start, "save B", "serve 1", "deliver 1")
    assert (w.client.base, w.client.local, w.client.state) == (Version(8, "A", INITIAL.tags), "B", "pending")

    w = trace(*start, "serve 1", "drop 1", "save B", "recover", "serve 2", "deliver 2",
              "dispatch")
    assert w.client.attempt == Attempt(2, "B", 8)

    w = trace(*start, "save original", "serve 1", "deliver 1")
    assert w.client.local == INITIAL.text and w.client.state == "pending"

    w = trace(*start, "save B", "serve 1")
    duplicate = w.wire[0]
    w = step(step(w, "deliver 1"), "dispatch")
    w = replace(w, wire=w.wire + (duplicate,))
    assert step(w, "deliver 1").client == w.client

    w = trace(*start, "save original", "recover", "serve 2", "deliver 2", "serve 1",
              "serve 3", "deliver 1", "deliver 3", "serve 4", "deliver 4",
              "dispatch", "serve 5", "deliver 5")
    assert w.client.state == "clean" and w.history[-1] == Version(9, INITIAL.text, INITIAL.tags)


def check_recovery(w, settled, bounds=DRAIN):
    """Stop new edits and faults. Deliver oldest messages first, recovering losses."""
    path = set()
    while w not in settled:
        assert w not in path, "Recovery loop after connectivity returned"
        path.add(w)
        if w.wire:
            msg = w.wire[0]
            verb = "serve" if msg.kind in ("put", "get", "getrev") else "deliver"
            event = f"{verb} {msg.token}"
        elif w.client.state == "pending":
            event = "dispatch"
        elif w.client.state in LIVE:
            event = "recover"
        elif w.client.state == "stalled":
            event = "resume"
        elif w.client.state == "merging":
            event = "apply"
        else:
            assert w.client.state in ENDS, f"upload: recovery stopped in {w.client.state}"
            break
        assert len(path) <= RECOVERY_BOUND, f"Recovery exceeded {RECOVERY_BOUND} steps"
        w = step(w, event, bounds)
    settled.update(path)


PARENTED = INITIAL._replace(parent=HOME)
# Tags kept in the file, or omitted; and a base under a parent folder.
SEEDS = (World(), World(client=Client(tags=None)),
         World(client=Client(base=PARENTED), history=(PARENTED,)))


def explore(depth, bounds):
    DECISIONS.clear()
    queue = deque((s, 0) for s in SEEDS)
    parents = {s: None for s in SEEDS}
    states = Counter()
    transitions = 0
    while queue:
        w, level = queue.popleft()
        states[w.client.state] += 1
        if level == depth:
            continue
        for event, after in edges(w, bounds):
            transitions += 1
            try:
                check(w, event, after)
            except AssertionError as error:
                path = [event]
                while parents[w] is not None:
                    w, event = parents[w]
                    path.append(event)
                raise AssertionError(f"Counterexample ({error}), from seed {SEEDS.index(w)}: "
                                     + " -> ".join(reversed(path)))
            if after not in parents:
                parents[after] = (w, event)
                queue.append((after, level + 1))
    settled = set()
    for w in parents:
        try:
            check_recovery(w, settled)
        except AssertionError as error:
            path = []
            while parents[w] is not None:
                w, event = parents[w]
                path.append(event)
            raise AssertionError(f"{error}, from seed {SEEDS.index(w)}, after: " + " -> ".join(reversed(path)))
    reached = set(states) | {w.client.state for w in settled}
    return len(parents), transitions, reached, Counter(DECISIONS)


STATES = {"clean", "pending", "refused", "review", "merging", "handoff", "stalled"} | set(LIVE)
EXPLORATIONS = (
    ("every peer action, refusal and fault", 6, FULL, STATES),
    ("two peer actions", 5, Bounds(peers=2, faults=False, refusable=False), STATES),
    ("three peer actions", 4, Bounds(peers=3, faults=False, refusable=False), STATES),
)


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are enabled.")
    scenarios()
    print("Five named scenarios passed.")
    for label, depth, bounds, expected in EXPLORATIONS:
        states, steps, reached, decisions = explore(depth, bounds)
        assert reached >= expected, f"{label}: reached {sorted(reached)}"
        print(f"{label.capitalize()}, depth {depth}: {states:,} distinct states, "
              f"{steps:,} transitions; all checks passed.")
        print("  Oracle agreed with every recovery decision: "
              + ", ".join(f"{decisions[k]:,} {k}" for k in
                          ("adopt", "rebase", "merging", "review", "handoff", "refused")) + ".")
    print(f"Recovery reached clean, refused, review or handoff from every explored state, "
          f"within {RECOVERY_BOUND} steps. Attempt budget {ATTEMPT_BUDGET} requests between resumes.")
    print(f"Bounds: one Note, from kept tags, omitted tags and a parent folder; "
          + "; ".join(f"{b.peers} peer action{'s' * (b.peers > 1)} to depth {d}" for _, d, b, _ in EXPLORATIONS)
          + f"; at most {WIRE} requests on the wire when sending.")
