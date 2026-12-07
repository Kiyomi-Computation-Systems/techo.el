"""Executable design model for one existing Note. Run with Python 3.10+.

Slice 0c, round 5: every PUT carries a request ID (Techo-Request-Id), the
server's slice 10, at the pin 748a236 (there since 453cf48, slice 0g). One
frozen request keeps one ID; after a lost answer it is sent again, the same,
and a server that keeps the contract replays a write that landed. An answer
without the echo comes from a server that ignored the header: the client
falls back to reviewing whatever it cannot know. The oracle knows which
request made each revision.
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
EMOJI = ("\u2764\ufe0f",)   # U+2764 U+FE0F: a tag the server refuses (400)
HUGE = "huge"    # stands for a body over 1 MiB (413)
KIND = "kind"    # stands for a replace that names another kind (409 kind_fixed)

# What an answer proves. The order of checks is in note-upload.md.
REFUSED = ("400", "409", "wrong_state", "413")  # not applied; no copy of a refused replace can apply later
UNKNOWN = ("500", "504")         # may have committed: send the same request again
FAULTS = ("503", "500", "504")   # a read that failed: read again
ATTEMPT_BUDGET = 4               # requests for one frozen request before it stalls
WIRE = 2                         # a request is sent only while fewer messages, requests and answers, are out

READS = {"get": "checking", "getrev": "fetching", "probe": "probing", "lookup": "looking"}
AGAIN = {"waiting": "put", "checking": "get", "fetching": "getrev", "probing": "probe", "looking": "lookup"}
LIVE = tuple(AGAIN)  # a request of the frozen write is outstanding
REQUESTS = ("put", "get", "getrev", "lookup", "sync")  # what the client sends; "sync" is the sync's own read
SYNC = 0  # the sync's read's token: one at a time, apart from the Note's own requests
SYNC_BUDGET = ATTEMPT_BUDGET  # sync reads sent with no mark read before the sync stalls, for the person to resume
UNSHOWN = -1  # a sync due with no mark shown: a 412 restored a proxy stripped, to a copy with the mark synced to
# A PUT's answers a modern route echoes. An unechoed answer that one would echo clears the flag.
# Never cleared by a 401, 500, 503, 504, the router's own 404 or 405, or a 413: no echo on those may
# be the server's own limit, refused before any route (the server's draft guide, docs/api.md, "Request
# IDs", "The echo"). The route's own 413 carries the echo, which sets the flag as any echo does.
ECHOED = ("ok", "replay", "stale", "400", "409", "wrong_state", "404", "reused")
OPEN = LIVE + ("stalled",)                  # the phases that hold a frozen request
RECORDS = ("merging", "review", "handoff")  # records that keep the request, the head and the true base
# M1r4: the hold's steps (rule 5), the node read again, then the lookup. Whatever meets a hold but its own
# answers (a timeout, a fault, a resume) leaves the request held and starts the hold again from its read:
# the hold sends nothing but reads and lookups, so going again is always safe.
HOLD = ("checking", "looking")
ENDS = ("clean", "unsettled", "refused", "review", "handoff", "dead", "stopped")
NOT_APPLIED = ("stale", "503", "401", "400", "404", "409", "wrong_state", "413")  # answers that settle a send
MERGE_REVIEWS = ("prose", "title", "normalization", "tag-cap")     # what a merge itself cannot decide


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
    rid: str | None = None   # the request ID: one per frozen request, recorded before the first send
    mark: int | None = None  # the mark its first copies carried: its base's (M1r2, rule 2); None: none
    was: "Version | None" = None  # the node as it was when the request was made: its base (rule 5)

    def __post_init__(self):
        object.__setattr__(self, "canonical", preview(self.tags))


class Message(NamedTuple):
    kind: str
    token: int
    data: Attempt | Version | int | tuple | None = None
    echo: bool = False  # the answer carried Techo-Request-Id back: this server keeps the contract
    rid: str | None = None  # the request ID an answer to a PUT is for
    # The restore mark (M1r2). On a PUT, the copy's Techo-Mark, None for none; on an answer, the
    # database's mark when it answered, None for an answer that shows none (restore-mark.md).
    mark: int | None = None


@dataclass(frozen=True)
class Client:
    local: str = INITIAL.text
    tags: tuple | None = INITIAL.tags
    title: str = INITIAL.title
    generation: int = 0
    base: Version = INITIAL           # the agreed base; while fetching and after, our write once read
    attempt: Attempt | None = None
    phase: str = "idle"
    token: int = 0
    conflict: Version | None = None   # the head a recovery decides against
    tag_ack: tuple | None = None
    sends: int = 0                    # requests for the frozen request, for the budget
    unresolved: bool = False          # a send may have landed: no answer, a 500, a 504, or a restart
    refused: Attempt | None = None    # the retired request a new save must differ from
    error: str | None = None          # durable: the last refusal, until the next freeze
    result: Doc | Review | str | None = None  # the merge, the review, or why it stalled
    ids: int = 0                      # request IDs made so far: each freeze takes a new one
    outcome: tuple | None = None      # (ID, revision) landed, or (ID, None) never: only from an echo
    stage: str | None = None          # the live phase a stall resumes
    keeps: bool = True                # durable: this server keeps slice 10's contract, as an earlier write showed
    fresh: bool = False               # durable: the flag never learnt, nothing sent to this server yet
    covered: bool = False             # the request record's mark: the flag set before its first send, and since
    given_up: tuple = ()              # (ID, If-Match, covered, landed revision, or "unknown" when not final)
    kept: tuple = ()                  # each given-up request as sent, for its recovery should it land (E2)
    # The restore mark (M1r2, restore-mark.md). Written only where it changes.
    mark: int | None = 0              # durable: the mark of the answer the base revision was read in (rule 1)
    synced: int | None = 0            # durable: the mark of the last sync (rule 3); None: none seen yet
    left: frozenset = frozenset()     # durable: marks synced away from: an answer showing one is late (rule 4)
    held: bool = False                # durable: the frozen request is held back until the lookup settles it (rule 5)
    reading: bool = False             # durable: rule 1: the frozen request was frozen to read its node again first, and
                                      # no PUT of it has gone out since
    suspect: int | None = None        # durable: an answer showed this mark, not the one synced to: a sync is due,
                                      # and its own read decides (rule 3); None: none due; UNSHOWN: none shown
    sync_sends: int = 0               # durable: the sync's reads sent since it fell due or was resumed
    sync_round: int = 0               # durable: the syncs that fell due; a read carries its own, and only an
                                      # answer to a read of the sync now due decides it (round 4)
    sync_stalled: str | None = None   # durable: why the sync stalled, for the person: "unanswered" (its reads, the
                                      # budget spent, got no answer that showed the mark) or "401"; None: not

    def __post_init__(self):
        # The record of a given-up request goes with its ID.
        rids = {g[0] for g in self.given_up}
        if any(a.rid not in rids for a in self.kept):
            object.__setattr__(self, "kept", tuple(a for a in self.kept if a.rid in rids))

    @property
    def state(self):
        if self.phase == "idle":
            # A given-up ID not yet settled: a copy may still land, so the node is not clean (D6).
            return ("unsettled" if self.given_up else "clean") if self.at_base() else "pending"
        return self.phase

    def at_base(self):
        """Compare: the latest save equals the base on every sent field."""
        return (self.local == self.base.text and self.title == self.base.title and self.base.tags is not None
                and effective_tags(self.tags, self.base.tags, self.tag_ack) == self.base.tags)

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
        """A refusal blocks only its own content: a save that differs frees the
        node, in Refused or in a recovery begun there (H2). A dead ID stays dead
        whatever is saved."""
        if self.refused is not None and not self.holds(self.refused):
            return replace(self, phase="idle" if self.phase == "refused" else self.phase, refused=None)
        return self

    def holds(self, attempt):
        return (self.local == attempt.text and self.title == attempt.title
                and same_raw(self.tags, attempt.tags))

    def same_life(self, version):
        return (version.state, version.parent) == (self.base.state, self.base.parent)

    def agrees(self, version):
        """The head shows every field the attempt sent, provably: omitted tags
        are the base's, and tags the client cannot fold never agree."""
        a = self.attempt
        tags = self.base.tags if a.tags is None else a.canonical
        return (version.text, version.title, version.tags) == (a.text, a.title, tags)

    def canonical_write(self, generation):
        if (generation == self.generation and self.tag_ack is not None
                and same_raw(self.tags, self.tag_ack[0])):
            return replace(self, tags=self.tag_ack[1], tag_ack=None)
        return self

    def acknowledge(self, version, a=None):
        """The raw tags request a sent (the frozen one by default) and their stored
        form, while the latest save keeps them: only from that request's own answer (D4)."""
        a = a or self.attempt
        if a.tags is not None and a.tags != version.tags and same_raw(self.tags, a.tags):
            return (a.tags, version.tags)
        return None

    def retire(self, **changes):
        return replace(self, attempt=None, sends=0, **({"reading": False} if self.reading else {}), **changes)

    def resting(self, **changes):
        """Retire to rest: Refused while the latest save is still the refused request,
        so refused content is never sent again on its own (G5)."""
        c = self.retire(**changes, **({} if "base" not in changes else self.marked()))
        applied = c.outcome is not None and c.refused is not None and c.outcome[0] == c.refused.rid
        # Refused is moot once the base equals the latest save (H2).
        held = c.refused is not None and c.holds(c.refused) and not applied and not c.at_base()
        return replace(c, phase="refused" if held else "idle", refused=c.refused if held else None)

    def record(self, **changes):
        """Merging, review and handoff keep the attempt, the head and the true base."""
        return replace(self, sends=0, **changes)

    def issue(self, kind):
        if self.attempt is not None and self.sends >= ATTEMPT_BUDGET:
            return replace(self, phase="stalled", stage=READS.get(kind, "waiting"), result="budget"), None
        token, sends = self.token + 1, self.sends + 1 if self.attempt else 1
        client = self
        if kind == "put" and self.attempt is None:
            # A new freeze takes a new ID, recorded with the request before it is sent.
            ids = self.ids + 1
            # Rule 1: a base held from before the client kept marks has none. Once it keeps one, the node
            # is read again before that base is written: the request is not sent, and the head read
            # decides it, as after an echoed 412 (nothing landed). Its copies would carry the mark synced to.
            unmarked = self.mark is None and self.synced is not None
            attempt = Attempt(self.generation, self.local, self.base.revision, self.tags, self.title,
                              rid=f"r{ids}", mark=self.synced if unmarked else self.mark, was=self.base)
            client = replace(self, ids=ids, attempt=attempt, error=None, unresolved=False, outcome=None,
                             covered=True)
            if unmarked:
                return replace(client, reading=True).issue("get")
            if self.fresh:
                kind = "probe"  # before the first write on a fresh flag: does this server keep the contract?
        if kind == "probe" and not client.fresh:
            kind = "put"  # the flag was learnt meanwhile, from another Note's answer: no question left
        if kind in READS:
            # The probe asks about a fresh ID, never used: its own token's.
            data = (client.outcome[1] if kind == "getrev" else f"q{token}" if kind == "probe"
                    else client.asking() if kind == "lookup" else None)
            # Every request names the request it is for; the server reads only a PUT's.
            return (replace(client, phase=READS[kind], token=token, sends=sends, result=None),
                    Message("lookup" if kind == "probe" else kind, token, data, False, client.attempt.rid))
        # A request is covered only while every send of it went out on a set flag. Its copy carries
        # the mark the base revision was read with (rule 2), none before any answer showed one.
        return (replace(client, phase="waiting", token=token, sends=sends, result=None,
                        covered=client.covered and client.keeps, fresh=False,
                        **({"reading": False} if client.reading else {})),   # its first PUT goes now
                Message(kind, token, client.attempt, mark=client.mark))

    def asking(self):
        """The given-up ID rule 9 asks about next; then, held back after a sync,
        the frozen request's own (rule 5)."""
        pending = next((rid for rid, _, _, landed in self.given_up if landed is None), None)
        return pending if pending is not None else self.attempt.rid

    def judge_mark(self, msg):
        """The restore mark's rules 3 and 4 (restore-mark.md), before anything else,
        from the answer alone. None: the answer goes the way it always did,
        either because it shows the mark the client synced to or because it
        shows none (not covered). Else what the mark makes of it: while a sync
        is due no answer settles anything, whatever mark it shows (the client
        does not know which database is serving); an answer from the database
        a restore replaced settles nothing; one showing another mark, or the
        first, settles nothing either: a sync is due, and its own read, sent
        after this answer was received, decides."""
        if self.suspect is not None:
            return self, None   # set aside: its request stays out, sent again or looked up once the sync decides
        if msg.mark is None and msg.kind == "restored":
            # A restored refusal that shows no mark (a proxy stripped it). To a copy with the mark synced to:
            # the database's is another, a sign of a restore with no mark to read: a sync is due. To a copy
            # with the base's older mark: any database refuses it, as one showing the mark synced to does.
            if self.mark == self.synced:
                return replace(self, suspect=UNSHOWN, sync_round=self.sync_round + 1), None
            msg = msg._replace(mark=self.synced)
        if msg.mark is None:
            return None
        if msg.mark in self.left:
            return self, None   # late, from the database a restore replaced: drop it (rule 4)
        if msg.mark != self.synced:
            # Another mark, or the first one met: this answer may be late, from a database a restore
            # replaced, so its mark is not taken. A sync is due (rule 3); the answer settles nothing.
            return replace(self, suspect=msg.mark, sync_round=self.sync_round + 1), None
        if msg.mark == self.synced:
            if msg.kind != "restored":
                return None
            if self.mark == self.synced:
                return self, None   # a late copy of the old mark refused: the base is read under the new one
            return self.synced_to(False)  # the base is from before the sync: hold the request, read the node
        return None

    def synced_to(self, new):
        """Rule 5, on the Note: NEW, the sync's read showed a restore (rule 3),
        every request sent with the old mark is now judged under the new one
        (rule 4) and held back. Else a 412 restored to a write whose base was
        read before the last sync: that request is held, the node read again.
        A frozen request is held and the head read again, then the lookup
        asked. A record (merging, review, handoff) living through the sync
        keeps nothing read under the old mark: its head is read again, and its
        request held as any other."""
        c = self
        if c.phase in ("dead", "stopped"):
            return c, None
        if c.attempt is None:
            return c, None      # nothing out: the next write sends its base's mark, and is judged on it
        if c.reading and c.phase not in RECORDS:
            # Rule 1's read: none of the request went out, so nothing is held; given-up IDs are asked anew.
            return replace(c, given_up=tuple(g[:3] + (None,) for g in c.given_up)), None
        if c.phase in RECORDS and not new:
            return c, None      # a record's head was read under the mark synced to: the sync read it again
        # What answers from the old database settled is judged again: every given-up ID is asked anew, and one
        # found landed, its landing kept in `outcome` alone, is given up again to be asked: the database now
        # serving settles it (rule 5; the M1r4 review). Its copies' record went with its landing, so its
        # unknown_request is not final (`covered` False).
        given_up = tuple(g[:3] + (None,) for g in c.given_up)
        if (c.outcome is not None and c.outcome[1] is not None and c.outcome[0] != c.attempt.rid
                and all(g[0] != c.outcome[0] for g in given_up)):
            given_up += ((c.outcome[0], c.outcome[1] - 1, False, None),)
        hold = dict(held=True, outcome=None, conflict=None, given_up=given_up)
        if c.phase == "stalled":
            return replace(c, stage="checking", **hold), None
        return replace(c, **hold).issue("get")

    def synced_read(self, msg):
        """The sync's own read (rule 3), sent after the answer that showed another
        mark was received, so served after it: the mark it shows is the
        database's since. The mark synced to: that answer was late, made by a
        database a restore replaced: its mark is left, and nothing else
        changes. None held: the first mark, taken. Another: a restore, synced
        to. A fault, a read that shows no mark, or a read no sync is due for
        decides nothing: the read goes again while one is due, within its
        budget (`sync_sends`), then the sync stalls for the person to resume.
        A 401 to it stalls the sync at once, shown as any 401 is (round 4)."""
        if msg.kind == "401" and self.suspect is not None:
            return replace(self, sync_stalled="401"), None
        if msg.kind != "mark" or self.suspect is None or msg.mark is None or msg.data != self.sync_round:
            return self, None   # a read of an earlier sync was served before the answer that brought this one
        c = replace(self, suspect=None, synced=msg.mark, left=leave(self.left, self.suspect, self.synced, msg.mark),
                    sync_sends=0, sync_stalled=None)
        if self.synced is None or msg.mark == self.synced:
            return c, None
        return c.synced_to(True)

    def as_it_was(self, head):
        """Rule 5: the node is as it was when the frozen request was made: the same
        revision and everything else a GET shows (text, title, tags, state, parent)."""
        return head == self.attempt.was

    def marked(self):
        """The base's mark, written only where it changes: the base is a revision
        read under the mark synced to (rule 1)."""
        return {} if self.mark == self.synced else {"mark": self.synced}

    def flag(self, msg):
        """An echo, or the lookup's own code, sets the flag; an answer without the
        echo where this server's route would carry one clears it. A 401, 500,
        503 or 504 carries no echo on any server, an unechoed 413 may be the
        server's own size limit, before any route, and a read takes no header:
        none of these clears it."""
        if msg.echo or msg.kind in ("found", "unknown"):
            return replace(self, keeps=True)
        if (self.phase == "waiting" and msg.kind in ECHOED
                or self.phase in ("probing", "looking") and msg.kind == "404"):
            return replace(self, keeps=False)
        return self

    def applied(self, msg):
        """The one rule for applied answers (E1): a 200 or a replay for any ID the
        client still records, this request's or a given-up one, is taken, whatever
        token carried it. A replay of a purged node is a dead ID (E3). Any other ID,
        or a revision at or below the base, is no news (D3); Dead and Stopped take
        nothing (E5)."""
        if self.phase in ("dead", "stopped"):
            return None
        r, node = (msg.data.revision, msg.data) if msg.kind == "ok" else msg.data
        if node is None:
            # Whatever ID it names, it is ours: the node is purged, and nothing more is sent.
            return self.retire(phase="dead", error="404", conflict=None, outcome=(msg.rid, r), given_up=()), None
        own = self.attempt is not None and msg.rid == self.attempt.rid
        given = next((g for g in self.given_up if g[0] == msg.rid), None)
        # The ID a record learned landed stays recorded: its 200 still teaches the base (G4).
        maker = self.phase in RECORDS and self.outcome is not None and msg.rid == self.outcome[0]
        if not (own or given or maker):
            return None
        if r <= self.base.revision or msg.kind == "replay" and self.outcome == (msg.rid, r):
            return self, None  # no news: the base is known at r, or a replay of a landing known (G4)
        if self.phase in RECORDS:
            return self.learn(msg, own), None
        if own:
            # This request's own answer, by whichever copy. The flag learns only from live answers.
            return self.took(msg)
        if self.attempt is None:
            # A resting node (clean, unsettled, pending, refused) never keeps a landed mark (E2).
            if msg.kind == "ok":
                # That write is the base: it took e to e + 1, so no other ID at e can land (D2). A
                # refusal holds while the latest save is the refused request (G5), unless this was it.
                # The acknowledgment from that request's own answer, as a live 200 gives it (H3, D4).
                a = next((x for x in self.kept if x.rid == msg.rid), None)
                c = replace(self, base=msg.data, given_up=(), tag_ack=self.acknowledge(msg.data, a) if a else None,
                            **self.marked())
                if c.refused is not None and (c.refused.rid == msg.rid or c.at_base()):
                    c = replace(c, phase="idle", refused=None)  # it applied, or the base is the save (H2)
                return c, None
            # A replay: recover that request as if it were frozen, with its copy and the head. The
            # refusal is kept: the recovery ends Refused while the latest save is still it (G5).
            a = next(x for x in self.kept if x.rid == msg.rid)
            c = replace(self, phase="idle", attempt=a, covered=given[2], unresolved=False, sends=0,
                        outcome=None, conflict=None, given_up=())
            return c.took(msg)
        marked = tuple((rid, e, cov, r if rid == msg.rid else landed) for rid, e, cov, landed in self.given_up)
        if self.phase == "looking":
            # The answer the lookup was asked for: go on as found; its own answer is stale (D5).
            return replace(self, given_up=marked).settle()
        # A request is frozen and out: rule 9 uses the mark after its 412.
        return replace(self, given_up=marked), None

    def took(self, msg):
        """This request landed, as its own 200 or replay says. Held after a sync,
        it is settled so (M1r4): the answer shows the mark synced to, so the
        database now serving holds it. Such a copy is out during a hold only
        after a crash lost the hold's release, its PUT already sent."""
        if self.held:
            self = replace(self, held=False)
        a = self.attempt
        if msg.kind == "ok":
            return self.adopt(msg.data, True), None  # an applied answer is true on any server (N5)
        r, node = msg.data
        if node.revision == r:
            return self.adopt(node._replace(text=a.text), True), None
        # Landed at r and written since: read our write's copy, then the head.
        return replace(self, outcome=(a.rid, r), given_up=(), conflict=None).issue("getrev")

    def learn(self, msg, own):
        """A record (merging, review, handoff) learns its true base and stays (E5):
        a 200, or a replay at r with the body sent; a replay past r, only that
        the write landed. An uncertainty review then says `settled`: the question
        that opened it is answered, and nothing is decided until the re-check
        (H1). A review with a real conflict keeps its reason."""
        r, node = (msg.data.revision, msg.data) if msg.kind == "ok" else msg.data
        # The request as sent: this one, or a given-up one kept. None for a landing learnt before
        # (the maker): then no acknowledgment, never another request's raw tags (D4).
        a = self.attempt if own else next((x for x in self.kept if x.rid == msg.rid), None)
        if msg.kind == "ok":
            ack = self.acknowledge(msg.data, a) if a is not None else None
            c = replace(self, base=msg.data, outcome=(msg.rid, r), given_up=(), tag_ack=ack, **self.marked())
        elif node.revision == r and a is not None:
            ours = node._replace(text=a.text)  # as the live adopt takes it, acknowledgment included
            c = replace(self, base=ours, outcome=(msg.rid, r), given_up=(), tag_ack=self.acknowledge(ours, a),
                        **self.marked())
        else:
            c = replace(self, outcome=(msg.rid, r), given_up=())  # landed at r; its copy unread
        if c.phase == "review" and c.result == Review("unresolved"):
            c = replace(c, result=Review("settled"))
        return c

    def recheck(self):
        """Leave a settled review: the ordinary reads, then the one Decide, on the
        true base (H1): our write's copy first when only its landing is known.
        Who issues it, and when, is slice 0d's."""
        c = replace(self, result=None, sends=0)
        return c.issue("getrev" if self.base.revision != self.outcome[1] else "get")

    def recover(self):
        """Timeout or restart, from whatever durable state survived: a send may
        be out that the state does not show. Send the same request again; a
        stall waits for its resume."""
        # Any restart that finds a frozen request: a crash may have lost the record of a PUT, unless
        # none was sent: rule 1's read comes first (durable).
        client = replace(self, unresolved=self.unresolved or self.attempt is not None and not self.reading)
        if self.suspect is not None:
            return client, None     # a sync is due: nothing but its read is sent; the timer waits (round 4)
        if self.held and self.phase in HOLD:
            return client.issue("get")   # M1r4: a hold met by anything but its own answers starts again
        if self.phase == "looking":
            return client.settle()  # ask what is still unsettled; a late answer may have settled it (D5)
        return client.issue(AGAIN[self.phase]) if self.phase in LIVE else (client, None)

    def resume(self):
        if self.held and self.stage in HOLD:
            return replace(self, sends=0).issue("get")   # M1r4: a hold resumed starts again from its read
        if self.stage == "looking":
            return replace(self, sends=0).settle()
        return replace(self, sends=0).issue(AGAIN[self.stage])

    def retry(self):
        """A user command: freeze a new request, with a new ID, from the latest save."""
        return replace(self, phase="idle", refused=None).issue("put")

    def receive(self, msg):
        """An answer, judged from itself and the record alone."""
        if msg.token == SYNC:
            return self.synced_read(msg)
        marked = self.judge_mark(msg)
        if marked is not None:
            return marked
        if msg.kind in ("ok", "replay"):
            # The flag is judged on every live write answer first, applied ones included (G1).
            live = self.attempt is not None and msg.token == self.token and self.phase == "waiting"
            taken = (self.flag(msg) if live else self).applied(msg)
            if taken is not None:
                return taken
        if self.attempt is None or msg.token != self.token or self.phase not in LIVE:
            return self, None
        self = self.flag(msg)
        if msg.kind == "401":
            # Not applied. Authentication is slice 0f; resume sends the same request.
            return replace(self, phase="stalled", stage=self.phase, result="401"), None
        if self.phase == "probing":
            if msg.kind in FAULTS and self.sends < ATTEMPT_BUDGET - 1:
                return self.issue("probe")  # ask again, while the write keeps a request of the budget
            # unknown_request: the flag is set; a plain 404: an older server. Unanswered: send uncovered.
            return self.issue("put")
        if self.phase != "waiting":
            return self.read(msg)
        a = self.attempt
        if msg.kind == "stale":
            # With the echo: this request did not land and never will; the base is e.
            # Without it: the fallback, which decides on the head alone.
            # Final only for a covered request: a send on a clear flag may have landed unstamped.
            return replace(self, outcome=(a.rid, None) if msg.echo and self.covered else None).issue("get")
        if msg.kind == "404":
            # The node is gone: a dead ID, nothing more is sent to it, whatever is
            # saved (slice 0h). It says nothing of whether our write landed (L2).
            return self.retire(phase="dead", error="404", conflict=None), None
        if msg.kind == "reused":
            # 409 request_id_reused: final for this ID, and the client's own fault. Stop.
            return self.retire(phase="stopped", error="request_id_reused", conflict=None), None
        if msg.kind in REFUSED:
            return self.refuse(msg.kind)
        # 503: not applied; 500, 504: may have landed. Either way, the same request again.
        return replace(self, unresolved=self.unresolved or msg.kind in UNKNOWN).issue("put")

    def read(self, msg):
        """An answer to a read of our write's copy or of the head, or to a lookup."""
        if msg.kind in FAULTS:
            if self.held and self.phase in HOLD:
                return self.issue("get")   # M1r4: a hold met by a fault starts again from its read
            return self.settle() if self.phase == "looking" else self.issue(AGAIN[self.phase])
        if self.phase == "looking":
            return self.looked(msg)
        if msg.kind in ("404", "norev"):
            # A content write always keeps its copy, so either 404 is a purge.
            return self.retire(phase="dead", error="404", conflict=None), None
        if msg.kind == "rev":
            # A write of ours as stored: the true base. A copy keeps no state or parent;
            # ours kept the base's. Only this request's own copy acknowledges its raw tags (D4).
            copy = msg.data
            ours = self.base._replace(revision=copy.revision, text=copy.text, tags=copy.tags, title=copy.title)
            ack = self.acknowledge(ours) if self.outcome[0] == self.attempt.rid else None
            return replace(self, base=ours, tag_ack=ack, **self.marked()).issue("get")
        if self.reading and msg.data == self.attempt.was:
            # Rule 1's read, before the first send: the node as it was. Its base is the head, read under
            # the mark synced to, and the request goes with it. Else decided as after an echoed 412, the
            # request still unsent (`reading` stays until a PUT of it goes, or it retires).
            c = replace(self, base=msg.data, attempt=replace(self.attempt, mark=self.synced), **self.marked())
            return c.issue("probe" if c.fresh else "put")
        # The head. After a 412 it is past e, so no copy at e can land any more: rule 9 first.
        return replace(self, conflict=msg.data).settle()

    def settle(self):
        """Rule 9, on the head read past e: every ID given up at e is settled
        before any decision (D2). One that landed took e to e + 1: it is the
        true base, and no other ID at e, this request's included, can land."""
        landed = [(rid, r) for rid, _, _, r in self.given_up if isinstance(r, int)]
        if landed:
            return replace(self, outcome=landed[0], given_up=()).issue("getrev")
        if any(r is None for *_, r in self.given_up) or self.held and self.outcome is None:
            return self.issue("lookup")   # held back after a sync: the frozen request's own too (rule 5)
        if self.given_up:
            # Only uncovered IDs not found so far: their outcome is unknown. Review, carrying them.
            return self.record(phase="review", result=Review("unresolved")), None
        return self.judge()

    def judge(self):
        """The decision for this request, every given-up ID settled as never."""
        head = self.conflict
        if self.held:
            if self.outcome == (self.attempt.rid, None):
                # Rule 5: it did not land and never will. The node as it was: the same request again,
                # its ID and its body, with the new mark, from that revision read again. Else it is
                # lost to the restore: a 412's Decide, from the node it was made from.
                if self.as_it_was(head):
                    c = replace(self, held=False, base=head, outcome=None, conflict=None, unresolved=False,
                                **self.marked())
                    return c.issue("put")
                return replace(self, held=False, base=self.attempt.was).decide(head), None
            self = replace(self, held=False)   # settled otherwise: a given-up write of ours landed
        if self.outcome is not None or not self.unresolved:
            # The true base is known: our write, or e when nothing landed.
            return self.decide(head), None
        # No promise, and a send may have landed: adopt only a head that is provably
        # the attempt while the latest save still is; review anything else.
        if self.holds(self.attempt) and self.agrees(head) and self.same_life(head):
            return self.adopt(head, False), None
        return self.record(phase="review", result=Review("unresolved")), None

    def looked(self, msg):
        """A lookup's answer, asked after the head read: its own code is its proof."""
        asked = next((g for g in self.given_up if g[3] is None), None)
        if asked is None and self.held and self.outcome is None:
            return self.looked_held(msg)
        if asked is None:
            return self.settle()  # settled meanwhile by a late answer: nothing was asked
        rid, e, covered, _ = asked
        if self.left:
            # After a sync, unknown_request is final only because every copy carried a mark (rule 5).
            sent = next((x for x in self.kept if x.rid == rid), None)
            covered = covered and sent is not None and sent.mark is not None
        if msg.kind == "found":
            r, node = msg.data
            if node is None:
                # That write landed; the node was purged since: the ID is dead.
                return self.retire(phase="dead", error="404", conflict=None, given_up=(), outcome=(rid, r)), None
            # That write took e to e + 1: the true base, and every other ID at e never landed.
            return replace(self, outcome=(rid, r), given_up=()).issue("getrev")
        if msg.kind != "unknown":
            # A plain 404: an older server after all. Nothing is final: review.
            return self.record(phase="review", result=Review("unresolved")), None
        # unknown_request after the head read: never, for a covered request; else not final.
        rest = tuple(g if g[0] != rid else g[:3] + ("unknown",) for g in self.given_up if g[0] != rid or not covered)
        return replace(self, given_up=rest).settle()

    def looked_held(self, msg):
        """The lookup's answer for the frozen request, held back after a sync
        (rule 5), asked after the head read. Found: it landed, the backup held
        it. unknown_request: it did not land and never will, but only because
        every copy carried a mark (else a copy with none can still land:
        review). A plain 404: nothing is final."""
        a = self.attempt
        if msg.kind == "found":
            r, node = msg.data
            if node is None:
                return self.retire(phase="dead", error="404", conflict=None, given_up=(), outcome=(a.rid, r),
                                   held=False), None
            return replace(self, outcome=(a.rid, r), held=False, given_up=()).issue("getrev")
        if msg.kind == "unknown" and a.mark is not None:
            return replace(self, outcome=(a.rid, None)).settle()
        return self.record(phase="review", result=Review("unresolved"), held=False), None

    def adopt(self, version, known):
        """Take version as the base; known: our write made it, as an applied
        answer or a replay says, rather than a head that only looks like it.
        Then it took e to e + 1, and every ID given up at e never lands (D2)."""
        a = self.attempt
        return self.resting(base=version, tag_ack=self.acknowledge(version), conflict=None,
                            outcome=(a.rid, version.revision) if known else None,
                            given_up=() if known else self.given_up)

    def refuse(self, code):
        """Retire a refused request and give its ID up, always: a copy may still be
        out, or a proxy may have sent one twice (D1). Rule 9 settles it."""
        a, held = self.attempt, self.holds(self.attempt)
        return self.retire(phase="refused" if held else "idle", refused=a if held else None, error=code,
                           conflict=None, given_up=self.given_up + ((a.rid, a.expected, self.covered, None),),
                           kept=self.kept + (a,)).rest()

    def rest(self):
        """A node never rests with a given-up ID known to have landed (E2): that
        write took e to e + 1, so it is recovered now, and every other ID at e,
        this refused one included, never lands."""
        landed = next((g for g in self.given_up if isinstance(g[3], int)), None)
        if landed is None:
            return self, None
        a = next(x for x in self.kept if x.rid == landed[0])
        return replace(self, phase="idle", attempt=a, covered=landed[2], unresolved=False, sends=0,
                       outcome=(landed[0], landed[3]), conflict=None, given_up=()).issue("getrev")

    def decide(self, head):
        base = self.base
        if not self.same_life(head):
            return self.record(phase="handoff", conflict=head)
        merged = merge(base, self.doc(), head, self.tag_ack)
        if isinstance(merged, Review):
            return self.record(phase="review", conflict=head, result=merged)
        kept = Content(self.local, effective_tags(self.tags, head.tags, self.tag_ack))
        if merged == Doc(kept.text, kept.tags, self.title):
            return self.resting(base=head, conflict=None)
        return self.record(phase="merging", conflict=head, result=merged)

    def apply(self):
        """Write the merge into the file and take the head as the base. A save
        since Decide is merged again against the recorded true base and head."""
        head = self.conflict
        merged = merge(self.base, self.doc(), head, self.tag_ack)
        if isinstance(merged, Review):
            return replace(self, phase="review", result=merged)
        tags = None if self.tags is None else merged.tags
        refused = self.refused
        if refused is not None and self.holds(refused):
            # A merge the client makes on its own does not free a refusal: the refused request
            # takes the merge, so nothing is sent until a save that differs, or a retry (H2).
            refused = replace(refused, text=merged.text, title=merged.title, tags=tags)
        return replace(self, local=merged.text, title=merged.title, tags=tags, generation=self.generation + 1,
                       result=None, tag_ack=None, refused=refused).resting(base=head, conflict=None)


def serve(history, msg, bare=frozenset(), purged=False, fault=None, stamps=frozenset(), modern=True, loose=False,
          mark=None):
    """Independent server. The key comes first (401); then body checks (400,
    413); in the job, when modern, the request ID before the node is read (a
    replay, or 409 request_id_reused); then the restore mark; then 404, the
    revision (412), the state (409 wrong_state), then the kind (409
    kind_fixed). A modern server echoes the ID on every answer to a PUT that
    its route makes, the body's 413 included; a fault (401, 503, 500, 504) is
    modelled without it. It also answers GET /v1/requests/{id}, whose own code
    is its proof: it takes no header, so it has no echo. After an upgrade
    (loose) the new build accepts the body the old refused as too large:
    validation may loosen across builds.

    MARK is the database's restore mark (M1r2), None for a server that shows
    none and checks none. It is on every answer about the node or a request,
    but not on a fault, nor on a 400 or 413 answered before anything is read
    (the guide, "The restore mark", "On answers"). A copy whose mark is not the
    database's is a 412 `restored`, echoed, nothing written; judged after the
    request ID, so a replay and request_id_reused stand whatever mark is sent."""
    head = history[-1]
    if fault in ("401", "503", "500") or (fault == "504" and msg.kind != "put"):
        return history, Message(fault, msg.token, msg.kind)  # a fault names the request it answers
    if msg.kind == "sync":
        return history, Message("mark", msg.token, msg.data, mark=mark)  # the sync's read: the database's mark now
    if msg.kind == "get":
        return history, (Message("404", msg.token, mark=mark) if purged
                         else Message("read", msg.token, head, mark=mark))
    if msg.kind == "getrev":
        if purged or msg.data > head.revision or msg.data in bare:
            return history, Message("norev", msg.token, mark=mark)
        copy = history[msg.data - history[0].revision]
        return history, Message("rev", msg.token, Version(copy.revision, copy.text, copy.tags,
                                                          title=copy.title), mark=mark)
    if msg.kind == "lookup":
        # The change that ID made: its revision and the node as it is now, or null
        # once purged; else a 404 of its own, unknown_request ("not so far").
        if not modern:
            return history, Message("404", msg.token, "lookup")  # no such route: a plain 404
        made = [r for rid, r in stamps if rid == msg.data]
        if made:
            return history, Message("found", msg.token, (made[0], None if purged else head._replace(text=None)),
                                    mark=mark)
        return history, Message("unknown", msg.token, mark=mark)
    a = msg.data
    if a.tags is not None and EMOJI[0] in a.tags:
        return history, Message("400", msg.token, None, modern, a.rid)
    if a.text == HUGE and not loose:
        return history, Message("413", msg.token, None, modern, a.rid)  # the route's own: echoed
    made = [r for rid, r in stamps if rid == a.rid] if modern else []
    if made and made[0] == a.expected + 1:
        # The same request: change nothing; answer the change it made and the node as it is now.
        node = None if purged else head._replace(text=None)
        return history, Message("replay", msg.token, (made[0], node), True, a.rid, mark)
    if made:
        return history, Message("reused", msg.token, None, True, a.rid, mark)  # 409 request_id_reused
    if mark is not None and msg.mark is not None and msg.mark != mark:
        return history, Message("restored", msg.token, None, True, a.rid, mark)  # 412 restored: nothing written
    if purged:
        return history, Message("404", msg.token, None, modern, a.rid, mark)
    if a.expected != head.revision:
        return history, Message("stale", msg.token, None, modern, a.rid, mark)
    if head.state == "trashed":
        return history, Message("wrong_state", msg.token, None, modern, a.rid, mark)  # 409 wrong_state
    if a.text == KIND:
        return history, Message("409", msg.token, None, modern, a.rid, mark)  # 409 kind_fixed
    head = head._replace(revision=head.revision + 1, text=a.text, title=a.title,
                         tags=server_tags(a.tags, head.tags))
    if fault == "504":
        return history + (head,), Message("504", msg.token, msg.kind, False, a.rid)
    return history + (head,), Message("ok", msg.token, head, modern, a.rid, mark)


@dataclass(frozen=True)
class Bounds:
    peers: int = 1          # peer actions on the server
    faults: bool = True     # 401, 503, 500 and 504 answers to any request
    refusable: bool = True  # local saves the server refuses: EMOJI (400), HUGE (413), KIND (409)
    edits: bool = True      # local saves at all
    loosen: bool = False    # a later deploy of the new build loosens validation once: HUGE lands from then
    duplicate: bool = False # a proxy may send a given-up PUT again
    restores: int = 0       # a backup, then `techo restore` from it once: a fresh mark (M1r2)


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
    modern: bool = True               # the server keeps slice 10's contract; else it ignores the header
    upgraded: bool = False            # the old server was upgraded once: same data, no IDs on earlier changes
    loosened: bool = False            # the new build redeployed with looser validation: same data, IDs kept
    stamps: frozenset = frozenset()   # the server's (ID, revision): the change each ID made
    previous: Client | None = None    # the client before its last request went out: a crash can return to it
    issued: int = 0                   # the highest token sent: tokens are never reused, across crashes too
    # Ghosts, from the wire and the world's events alone, never from the client's fields.
    landed: frozenset = frozenset()   # (revision, ID) for each write of ours the server applied
    requests: frozenset = frozenset() # (ID, request) for each PUT sent
    never: frozenset = frozenset()    # IDs the client has concluded will never land
    seen: frozenset = frozenset({INITIAL.revision})  # revisions whose content reached the client
    spent: int = 0                    # requests since the current attempt's first send, a resume or a crash
    attempt: str | None = None        # the ID of the request the latest request named
    put: bool = False                 # a PUT of it has gone out
    first: str | None = None          # the kind of its first request: a "get" is rule 1's read, before any PUT
    doubt: frozenset = frozenset()    # its PUT tokens no "not applied" answer has settled
    live: frozenset = frozenset()     # tokens sent since the last restart: their answers are delivered
    restarted: bool = False           # a restart since that request's first send
    dead: bool = False                # a delivered answer proved the node purged
    evidence: bool = True             # an echo, or a lookup's own code, seen (as the seeds' earlier write), none denied since
    uncovered: frozenset = frozenset()  # IDs with a PUT sent while there was no such evidence
    abandoned: frozenset = frozenset()  # IDs whose refusal the client took: given up (D1)
    known: frozenset = frozenset()    # IDs an answer the client took has settled: landed, or never (rule 9)
    asks: frozenset = frozenset()     # (token, ID, past) per lookup: past, asked after a head read past its If-Match
    read: Version | None = None       # the head the latest read the client took answered, for this request
    shown: frozenset = frozenset()    # IDs an answer delivered to the client showed landed: a 200, a replay, a found
    barred: bool = False              # the client was told of a refusal of its latest save; no save or retry since
    then: tuple = (frozenset(), frozenset(), None, frozenset(), False)  # abandoned, known, read, shown, barred at previous
    # The restore mark (M1r2): the database's, None for a server that shows none and checks none (a
    # server before it); a backup of the data (history, stamps, bare, purged, landed), once; whether
    # the server was restored from it, a fresh mark taken. After a restore the checks are restore_check's.
    mark: int | None = 0
    backup: tuple | None = None
    restored: bool = False
    strips: str | None = None         # a proxy strips Techo-Mark: from the sync's read ("sync"), or from all ("all")
    again: bool = False               # M1r4: restored a second time, from the same backup, during a hold

    @property
    def unsure(self):
        """Whether a send of the current request may have landed, as far as the
        client can know: one is unsettled, or a restart lost what it knew."""
        return self.restarted or bool(self.doubt)


def enqueue(wire, effect):
    return wire if effect is None else wire + (effect,)


def post(w, client, effect, wire, restart=False, prior=None):
    """Set the client and send its effect, updating the ghosts from the wire.
    prior: the ghosts of the client's records as they stood with w.client."""
    spent, ghost, doubt, live, requests = w.spent, w.attempt, w.doubt, w.live, w.requests
    restarted, put, asks, read, first = w.restarted, w.put, w.asks, w.read, w.first
    if restart:
        # A restart loses what was known of a request's sends, unless none can be out: rule 1's read
        # went first and no PUT of it since.
        live, restarted, spent = frozenset(), ghost is not None and (put or first != "get"), 0
    # A crash returns to the client before its last request went out: an answer
    # that retires the request is lost with it. Never past a freeze: the request
    # record is written before its first send.
    previous = w.previous if (client.attempt == w.client.attempt or effect is None) and not restart else None
    if effect is not None:
        previous = None
        rid = effect.data.rid if effect.kind == "put" else effect.rid
        if rid is not None and rid != ghost:
            # The first request of a new freeze, its probe or its PUT.
            ghost, doubt, restarted, spent, put, read, first = rid, frozenset(), False, 0, False, None, effect.kind
        spent += 1
        live |= {effect.token}
        if effect.kind == "lookup" and effect.data in dict(requests):
            e = dict(requests)[effect.data].expected
            asks |= {(effect.token, effect.data, read is not None and read.revision > e)}
        if effect.kind == "put":
            put = True
            doubt |= {effect.token}
            requests |= {(effect.data.rid, effect.data)}
            if not w.evidence:
                w = replace(w, uncovered=w.uncovered | {effect.data.rid})
        if client.attempt is not None and client.attempt == w.client.attempt and not restart:
            previous = replace(w.client, covered=client.covered)  # the mark is written before the send
        if w.client.reading and not client.reading and client.phase in ("waiting", "probing"):
            previous = None   # rule 1's read ends: its base and the send written before the first send goes
    then = (prior or (w.abandoned, w.known, w.read, w.shown, w.barred)) if previous is not w.previous else w.then
    return replace(w, client=client, wire=enqueue(wire, effect), spent=spent, attempt=ghost, requests=requests,
                   doubt=doubt, live=live, restarted=restarted, put=put, previous=previous, asks=asks, read=read,
                   first=first,
                   then=then, issued=max(w.issued, effect.token if effect else 0))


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
    # DELETE /v1/nodes/{id} purges only a trashed node, at its revision + 1
    # (docs/api.md:288): a peer purging an active node trashes it first.
    history, bare = w.history, w.bare
    if head.state != "trashed":
        history, bare = history + (up._replace(state="trashed"),), bare | {up.revision}
    gone = history[-1]._replace(revision=history[-1].revision + 1, state="purged")
    yield "peer purge", replace(w, history=history + (gone,), bare=bare | {gone.revision}, peers=w.peers + 1,
                                purged=True)


def shown(msg):
    """The revisions whose content an answer gives the client."""
    if msg.kind in ("ok", "read", "rev"):
        return {msg.data.revision}
    if msg.kind == "replay" and msg.data[1] is not None and msg.data[1].revision == msg.data[0]:
        return {msg.data[0]}
    return set()


def edges(w, bounds=FULL):
    """Requests and replies may be dropped. Server execution and delivery are separate."""
    c = w.client
    for value in (TEXTS + ((HUGE, KIND) if bounds.refusable else ())) * bounds.edits:
        if c.local != value:
            yield "save " + value, replace(w, client=c.save(value), previous=None, barred=False)
    for value in TITLES * bounds.edits:
        if c.title != value:
            yield "title " + value, replace(w, client=c.save_title(value), previous=None, barred=False)
    for label, tags in TAGS.items():
        if c.tags != tags and bounds.edits and (bounds.refusable or tags != EMOJI):
            yield label, replace(w, client=c.save_tags(tags), previous=None, barred=False)
    if w.peers < bounds.peers and not w.purged:
        yield from peer_actions(w)
    if not w.modern and not w.upgraded:
        # The server is upgraded to slice 10, once: no downgrade (an older build refuses a migrated database).
        yield "upgrade", replace(w, modern=True, upgraded=True)
    if bounds.loosen and w.modern and not w.upgraded and not w.loosened:
        # The new build is deployed again with looser validation: a copy it refused before may land.
        yield "loosen", replace(w, loosened=True)
    if bounds.restores and w.backup is None and w.mark is not None:
        # `techo backup`: the data as it is now, IDs included.
        yield "backup", replace(w, backup=(w.history, w.stamps, w.bare, w.purged, w.landed))
    if bounds.restores and w.backup is not None and not w.restored:
        # `techo restore` from it: the backup's data, IDs and all, under a mark it never had.
        history, stamps, bare, purged, landed = w.backup
        yield "restore", replace(w, history=history, stamps=stamps, bare=bare, purged=purged, landed=landed,
                                 mark=w.mark + 1, restored=True)
    if bounds.restores > 1 and w.restored and not w.again and c.held:
        # M1r4: `techo restore` again, from the same backup, while a request is held from the first: a mark
        # of its own. The hold meets it as any answer showing another mark: a sync, then the hold again.
        history, stamps, bare, purged, landed = w.backup
        yield "restore again", replace(w, history=history, stamps=stamps, bare=bare, purged=purged, landed=landed,
                                       mark=w.mark + 1, again=True)
    if bounds.duplicate and len(w.wire) < WIRE:
        # A proxy or a transport retry sends a given-up PUT again (D1's reason): its own copy.
        sent = dict(w.requests)
        for rid in sorted(w.abandoned):
            token = -int(rid[1:])
            if not any(m.token == token for m in w.wire):
                yield f"duplicate {rid}", replace(w, wire=w.wire + (Message("put", token, sent[rid],
                                                                             mark=sent[rid].mark),))
    if w.modern and not c.keeps:
        # The flag is the server's: another Note's write is answered with the echo. (Its mark is that
        # Note's to judge; this one meets marks on its own answers.)
        yield "elsewhere", replace(w, client=replace(c, keeps=True, fresh=False), evidence=True, previous=None)
    if c.suspect is not None and not c.sync_stalled and len(w.wire) < WIRE:
        # The sync's own read, due while an answer's mark is unjudged; sent again on its timer, one still out
        # or not (a read can answer after its resend, or after the stall), until one shows a mark, within its
        # budget: then the sync stalls, for the person to see and resume (S2-C; round 4).
        if c.sync_sends >= SYNC_BUDGET:
            yield "sync", replace(w, client=replace(c, sync_stalled="unanswered"))
        else:
            yield "sync", replace(w, client=replace(c, sync_sends=c.sync_sends + 1),
                                  wire=w.wire + (Message("sync", SYNC, c.sync_round),))
    if c.sync_stalled:
        yield "resume sync", replace(w, client=replace(c, sync_stalled=None, sync_sends=0))
    if c.suspect is not None:
        # While a sync is due the Note sends nothing but the sync's read (round 4): a dispatch, a timer's resend
        # or a re-check waits, a step that changes nothing; no budget is spent, nothing is hidden, and after the
        # sync decides the work goes on by itself. The person's resume or retry is kept, durably, and its
        # request waits for the sync like any other (round 5): the stall or the refusal is left now.
        waits = [e for e, on in (("dispatch", c.state == "pending"),
                                 ("recheck", c.phase == "review" and c.result == Review("settled"))) if on]
        for e in waits:
            yield f"{e} waits", w
        if c.phase == "stalled":
            yield "resume while syncing", replace(w, client=replace(c, phase=c.stage, sends=0, result=None), spent=0)
        if c.phase == "refused":
            yield "retry while syncing", replace(w, client=replace(c, phase="idle", refused=None), barred=False)
        if c.phase in LIVE and len(w.wire) < WIRE:
            # A timeout: as any restart, a send may have landed (`unresolved`); the resend waits.
            yield "recover waits", post(w, *c.recover(), w.wire, restart=True)
    if c.phase == "merging":
        yield "apply", replace(w, client=c.apply(), previous=None)
    if c.phase == "review" and c.result == Review("settled") and len(w.wire) < WIRE and c.suspect is None:
        # The re-check: the user's, or slice 0d's, command to leave a settled review (H1).
        yield "recheck", post(replace(w, spent=0), *c.recheck(), w.wire)
    if len(w.wire) < WIRE:
        sends = c.suspect is None    # while a sync is due the Note's sends wait (above)
        if sends and c.state == "pending":
            yield "dispatch", post(w, *c.issue("put"), w.wire)
        if sends and c.phase in LIVE:
            # Restart and timeout retain the same durable data. Send the same
            # request again; a copy queued before the restart can still commit.
            yield "recover", post(w, *c.recover(), w.wire, restart=True)
        if w.previous is not None:
            # A crash that lost the client's last transition after its request
            # went out: restart from the state before it.
            # The dead ghost goes with the rolled-back answer: the client will learn it again.
            restored = replace(w.previous, token=max(w.previous.token, w.issued))
            # What the client took since is lost with it: the ghosts of its records go back too.
            abandoned, known, read, told, barred = w.then
            yield "crash", post(replace(w, dead=False, abandoned=abandoned, known=known, read=read, shown=told,
                                        barred=barred),
                                *restored.recover(), w.wire, restart=True)
        if sends and c.phase == "stalled":
            yield "resume", post(replace(w, spent=0), *c.resume(), w.wire)
        if sends and c.phase == "refused":
            yield "retry", post(replace(w, barred=False), *c.retry(), w.wire)
    for i, msg in enumerate(w.wire):
        rest = w.wire[:i] + w.wire[i + 1:]
        yield f"drop {msg.token}", replace(w, wire=rest)
        if msg.kind in REQUESTS:
            for verb, fault in SERVES[:1 + 4 * bounds.faults]:
                history, reply = serve(w.history, msg, w.bare, w.purged, fault, w.stamps, w.modern,
                                       w.upgraded or w.loosened, w.mark)
                if w.strips == "all" or w.strips == "sync" and msg.kind == "sync":
                    reply = reply._replace(mark=None)   # a proxy strips the mark (not covered: S2-C, S3-3)
                landed, stamps = w.landed, w.stamps
                if len(history) > len(w.history):
                    landed |= {(history[-1].revision, msg.data.rid)}
                    if w.modern:
                        stamps |= {(msg.data.rid, history[-1].revision)}
                yield f"{verb} {msg.token}", replace(w, history=history, landed=landed, stamps=stamps,
                                                     wire=enqueue(rest, reply))
        elif msg.token == SYNC or unjudged(c, msg):
            # The sync's own read, or an answer whose mark the client does not take (rule 3 or 4): the
            # ghosts learn nothing from it.
            yield f"deliver {msg.token}", post(w, *c.receive(msg), rest)
        else:
            acted = msg.token == c.token and c.phase in LIVE and c.attempt is not None
            settled = msg.token in w.live and msg.kind in NOT_APPLIED
            purge = (msg.kind in ("404", "norev") and msg.data != "lookup"
                     or msg.kind in ("replay", "found") and msg.data[1] is None)
            d, effect = c.receive(msg)
            deliverable = msg.token in w.live
            write = msg.rid is not None and msg.kind in ECHOED
            proof = deliverable and (msg.echo or msg.kind in ("found", "unknown"))
            denial = deliverable and (write and not msg.echo or msg.kind == "404" and msg.data == "lookup")
            asked = next((x for token, x, _ in w.asks if token == msg.token), None)
            landing = msg.rid if msg.kind in ("ok", "replay") else asked if msg.kind == "found" else None
            null = msg.kind == "replay" and msg.data[1] is None
            v = replace(w, doubt=w.doubt - {msg.token} if settled else w.doubt,
                        # The purge is shown by an answer the client took, or by any replay of a purged node.
                        dead=w.dead or (acted and purge) or null,
                        shown=w.shown | ({landing} if landing else set()),
                        # Content the client takes: its own answers, and applied answers for this
                        # request or a given-up one, by any copy (E1).
                        seen=w.seen | shown(msg) if acted or msg.kind in ("ok", "replay")
                        and msg.rid in (w.abandoned - w.known) | {w.attempt} else w.seen,
                        evidence=(w.evidence or proof) and not denial,
                        never=w.never | beliefs(c, d, msg),
                        abandoned=w.abandoned | ({msg.rid} if acted and msg.kind in REFUSED else set()),
                        # Told of a refusal while the latest save is still the refused request.
                        barred=w.barred or acted and msg.kind in REFUSED and held(c, c.attempt),
                        known=w.known | taught(w, msg, acted),
                        read=msg.data if acted and msg.kind == "read" else w.read)
            yield f"deliver {msg.token}", post(v, d, effect, rest,
                                               prior=(w.abandoned, w.known, w.read, w.shown, w.barred))


def leave(left, shown, synced, mark):
    """The marks left once the sync's read showed MARK: the one the answer that
    brought the sync SHOWED and the one SYNCED to before, unless either is
    MARK, the database's now. One rule for the first mark, the same mark and
    a restore (restore-mark.md, `write-marks-left`)."""
    return frozenset((left | {shown, synced}) - {mark, None, UNSHOWN})


def unjudged(c, msg):
    """Whether the client sets MSG aside for its mark alone: any answer while a sync is due; one synced away
    from, or another than (or a first before) the one synced to; a 412 restored with no mark shown to a copy
    with the mark synced to. From the client's record and the answer, as the client judges it."""
    if c.suspect is not None:
        return True
    if msg.mark is None:
        return msg.kind == "restored" and c.mark == c.synced
    return msg.mark in c.left or msg.mark != c.synced


CODES = {"stale": (412, "precondition_failed"), "reused": (409, "request_id_reused"),
         "400": (400, "invalid_request"), "409": (409, "kind_fixed"), "wrong_state": (409, "wrong_state"),
         "413": (413, "payload_too_large"), "unknown": (404, "unknown_request"),
         "404": (404, "not_found"), "norev": (404, "not_found"), "401": (401, "unauthorized"),
         "503": (503, "unavailable"), "500": (500, "internal"), "504": (504, "timeout"),
         "restored": (412, "restored")}


def answer(msg):
    """An answer as the wire carries it: status, code, replayed, echo, the item's revision."""
    status, code = CODES.get(msg.kind, (200, None))
    revision = (msg.data[0] if msg.kind in ("replay", "found")
                else msg.data.revision if msg.kind in ("ok", "read", "rev") else None)
    node = msg.data[1] if msg.kind in ("replay", "found") else None
    return {"status": status, "code": code, "replayed": msg.kind == "replay", "echo": msg.echo,
            "revision": revision, "node_revision": node.revision if node is not None else None,
            "mark": msg.mark}


def taught(w, msg, acted):
    """The IDs an answer the client takes settles, from the wire alone: an
    applied answer, a replay or a found names the one write that took its
    If-Match e to e + 1, so every ID of ours at e is settled; a covered ID's
    unknown_request asked after a head read past its If-Match is never."""
    sent = dict(w.requests)
    late = msg.kind in ("ok", "replay") and (msg.rid in w.abandoned or msg.rid == w.attempt)  # any copy (E1)
    if not (acted or late):
        return set()
    if msg.kind in ("ok", "replay"):
        rid = msg.rid
    elif msg.kind in ("found", "unknown"):
        rid = next((x for token, x, _ in w.asks if token == msg.token), None)
        if rid is None:
            return set()
        if msg.kind == "unknown":
            past = (msg.token, rid, True) in w.asks
            return {rid} if past and rid not in w.uncovered else set()
    else:
        return set()
    e = sent[rid].expected
    return {x for x, a in sent.items() if a.expected == e}


def beliefs(c, d, msg):
    """The IDs the client has just concluded will never land: a final 412 or
    refusal, and the given-up IDs it drops as settled. A record of the
    client's conclusions, kept to check them against the server's truth."""
    gone = {g[0] for g in c.given_up} - {g[0] for g in d.given_up}
    if d.outcome and d.outcome[1] is not None:
        gone -= {d.outcome[0]}
    if msg.kind == "ok":
        gone -= {msg.rid}
    if d.outcome != c.outcome and d.outcome and d.outcome[1] is None:
        gone |= {d.outcome[0]}
    return gone


def step(w, event, bounds=FULL):
    for name, after in edges(w, bounds):
        if name == event:
            check(w, name, after)
            return after
    raise AssertionError(f"Unavailable event {event} in {w}")


def at(w, revision):
    return w.history[revision - w.history[0].revision]


def lands(w, msg):
    """Whether a PUT still on the wire could yet be applied: by this build, or by
    a later one, which may take HUGE (an upgrade, or a looser deploy)."""
    a, head = msg.data, w.history[-1]
    if w.modern and any(rid == a.rid for rid, _ in w.stamps):
        return False  # a replay changes nothing
    refused = a.text == KIND or bool(a.tags and EMOJI[0] in a.tags)
    return not w.purged and a.expected == head.revision and head.state != "trashed" and not refused


def true_base(w, a):
    """Ground truth, not content: the revision a request of ours with this
    If-Match made (one at most can), else the one it expected."""
    sent = dict(w.requests)
    ours = [r for r, rid in w.landed if sent[rid].expected == a.expected]
    return at(w, ours[0] if ours else a.expected)


def life(version):
    return version.state, version.parent


def held(c, attempt):
    return ((c.local, c.title) == (attempt.text, attempt.title) and (c.tags is None) == (attempt.tags is None)
            and set(c.tags or ()) == set(attempt.tags or ()))


def server_kind(w):
    return "with the ID" if w.modern else "without it"


DECISIONS = Counter()  # (server kind, decision)
REVIEWS = Counter()    # (server kind, reason)
RESTORES = Counter()   # what the restore paths reached (M1r2)


def oracle_ack(w, tags):
    """The acknowledgment ground truth gives for these raw tags: the server's
    own folding of them, once it has stored them for a request of ours."""
    if tags is None:
        return None
    sent = dict(w.requests)
    if any(same_raw(sent[rid].tags, tags) for _, rid in w.landed):
        return (tags, server_tags(tags))
    return None


def at_e(w, rid):
    """Our IDs sent with the same If-Match as rid, rid included: the ghosts' record."""
    sent = dict(w.requests)
    if rid not in sent:
        return {rid}
    return {x for x, a in sent.items() if a.expected == sent[rid].expected}


def uncertain(w):
    """Whether a send of the request, or of an ID given up at its If-Match, went
    out while the client had no evidence this server keeps the contract: then
    412, 404 and unknown_request are never final, and a review as uncertain is
    allowed. From the ghosts alone."""
    if w.attempt is None:
        return False
    return bool(({w.attempt} | (at_e(w, w.attempt) & w.abandoned)) & w.uncovered)


def check_decision(w, v, msg):
    """Precision: a recovery ends where the server's history says it should.
    The oracle's inputs are ground truth: the true base and e from the
    server's history, the head from the answer, and the acknowledgment from
    what the server stored. Where a client field picks the path (outcome,
    unresolved), the check is OF that choice, held to the ghosts."""
    c, d = w.client, v.client
    a, kind = c.attempt, server_kind(v)
    if d.phase == "dead":
        DECISIONS[kind, "dead"] += 1
        gone = msg.kind in ("404", "norev") or msg.kind == "found" and msg.data[1] is None
        assert gone and v.purged, "upload: a read finds a dead ID only when it was purged"
        return
    if d.phase in OPEN:
        if msg.kind == "rev":
            assert d.base == true_base(v, a) and c.outcome[1] == d.base.revision, \
                "upload: our write's copy is the true base"
        return
    e, truth = at(v, a.expected), true_base(v, a)
    head = v.read  # the head the server answered the client's read with, not the client's record
    sent = dict(v.requests)
    given = at_e(v, a.rid) & v.abandoned
    ours = [rid for _, rid in v.landed if sent[rid].expected == a.expected]
    merged = merge(truth, c.doc(), head, oracle_ack(v, c.tags))
    kept = Doc(c.local, effective_tags(c.tags, head.tags, oracle_ack(v, c.tags)), c.title)
    got = Doc(d.local, effective_tags(d.tags, d.base.tags, oracle_ack(v, d.tags)), d.title)
    if c.outcome is None and c.unresolved:
        # The fallback, which the client chose: allowed only for a request sent on a clear flag,
        # and only once every ID given up at e is settled (D2).
        assert a.rid in v.uncovered or not v.modern, "upload: a covered request never falls back"
        if d.phase in ("idle", "refused"):  # at rest; Refused while the latest save is still refused (G5)
            assert given <= v.known and all(rid == a.rid for rid in ours), \
                "Rule 9: the fallback adopts only once every ID given up at e is settled, none landed"
        if d.phase == "review":
            REVIEWS[kind, "unresolved" if isinstance(merged, Review) else "unresolved, needless"] += 1
            assert (d.result, d.base, d.conflict) == (Review("unresolved"), e, head), \
                "upload: an uncertain outcome reviews, carrying e and the head"
        else:
            DECISIONS[kind, "adopt"] += 1
            assert d.phase in ("idle", "refused") and d.base == head and got == merged, \
                f"upload: adopted where the history merges to {merged}"
            assert life(head) == life(e), "upload: adopt only within one lifecycle and parent"
        return
    if (d.phase, d.result) == ("review", Review("unresolved")):
        unknown = given - v.known
        # Rule 9 waits on an earlier request the lookup cannot settle: it reviews (C).
        REVIEWS[kind, "an earlier request unknown" if unknown
                else "unresolved" if isinstance(merged, Review) else "unresolved, needless"] += 1
        assert uncertain(v), "upload: review as uncertain only when a send went out on a clear flag"
        assert unknown <= v.uncovered or msg.kind == "404", \
            "upload: only an uncovered request's not-so-far leaves its outcome unknown"
        return
    # The merge base the client decides on: our own landed write, never a peer's (D6).
    assert c.base.revision == truth.revision, "upload: our own landed write is the base, never merged as a peer's"
    if d.phase == "handoff":
        DECISIONS[kind, "handoff"] += 1
        assert life(head) != life(e), "upload: hand off only for a lifecycle or parent change"
        assert d.base == truth and d.local == c.local, "upload: a handoff carries the true base and the save"
        return
    assert life(head) == life(e), "upload: adopt or merge only within one lifecycle"
    if d.phase in ("idle", "refused"):  # at rest; Refused while the latest save is still refused (G5)
        DECISIONS[kind, "rebase"] += 1
        assert d.base == head and got == merged, f"upload: kept the local save where the history merges to {merged}"
    elif d.phase == "merging":
        DECISIONS[kind, "merging"] += 1
        assert d.base == truth and d.result == merged != kept, \
            f"upload: merged to {d.result} on {d.base} where the history merges to {merged} on {truth}"
    else:
        assert d.phase == "review", "upload: a recovery decides"
        if d.result == Review("normalization") and not isinstance(merged, Review):
            # The client does not know the folding the server stored: a needless review, never a loss.
            REVIEWS[kind, "normalization, needless"] += 1
            assert d.base == truth, "upload: a review carries the true base"
            return
        REVIEWS[kind, d.result.reason] += 1
        assert d.base == truth and d.result == merged, f"upload: review on {d.base} where {truth} merges to {merged}"


def lands_now(w, m):
    """Whether a PUT on the wire can still apply in the database now serving:
    `lands`, and its mark is that database's, or none, or it checks none."""
    return lands(w, m) and (m.mark is None or w.mark is None or m.mark == w.mark)


def called_landed(c, d, msg):
    """(ID, revision) for each request the client has just called landed: an outcome learnt, a given-up ID
    marked landed, or the base moved to an applied answer or a replay of ours."""
    out = set()
    if d.outcome != c.outcome and d.outcome and d.outcome[1] is not None:
        out.add(d.outcome)
    out |= {(g[0], g[3]) for g in d.given_up if isinstance(g[3], int)} - \
        {(g[0], g[3]) for g in c.given_up if isinstance(g[3], int)}
    if msg is not None and msg.kind in ("ok", "replay") and d.base != c.base:
        out.add((msg.rid, msg.data.revision if msg.kind == "ok" else msg.data[0]))
    return out


def restore_check(before, event, after):
    """The checks once the server was restored (M1r2, restore-mark.md). The one
    lineage's checks (the base in the history, never moving back, the oracle's
    true base) no longer hold; these do, on every transition."""
    c, d = before.client, after.client
    if not event.startswith(("save ", "title ", "tags ")) and event not in ("apply", "crash"):
        assert (d.local, d.title, d.tags) == (c.local, c.title, c.tags), \
            "restore: only a save or an apply changes the local copy"
    msg = None
    if event.startswith("deliver "):
        msg = next(m for m in before.wire if m.token == int(event.split()[1]))
    # Rule 4: an answer made by the database a restore replaced settles nothing.
    if msg is not None and msg.mark is not None and msg.mark in c.left:
        assert d == c, "restore: an answer from the database the restore replaced settled something"
    # Rule 3: while a sync is due the client does not know which database is serving: no answer but the
    # sync's own read settles anything, whatever mark it shows.
    if msg is not None and msg.token != SYNC and c.suspect is not None:
        assert d == c, "restore: an answer settled something while a sync was due"
    # S1-A (the M1r2 review, round 3): once the client has a sign of the restore (a sync due, or the mark of
    # the database now serving synced to), no request is called landed unless that database holds it.
    if (c.suspect is not None or c.synced == after.mark) and event != "crash":
        for rid, r in called_landed(c, d, msg):
            assert (r, rid) in after.landed, \
                "S1-A: after a sign of the restore, a request called landed the database now serving does not hold"
    replies = [m for m in after.wire if m not in before.wire and m.kind not in REQUESTS]
    for m in replies:
        if m.kind == "restored":
            # R2: a copy of a write that landed in the database now serving is replayed, never refused.
            assert not any(rid == m.rid for rid, _ in after.stamps), "R2: a landed write's copy refused restored"
    sent = dict(after.requests)
    for r, rid in after.landed - before.landed:
        served = next(m for m in before.wire if m.token == int(event.split()[1]))
        a = sent[rid]
        if served.mark is not None and after.mark is not None:
            assert at(before, a.expected) == a.was, \
                "restore: a write of ours that carried the mark landed on a version it never saw"
    ids = [rid for _, rid in after.landed]
    assert len(ids) == len(set(ids)), "S1: no request changes the database now serving twice"
    if d.outcome != c.outcome and d.outcome is not None and msg is not None and msg.mark == after.mark:
        rid, r = d.outcome
        if r is not None:
            assert (r, rid) in after.landed, "S2m: a landed belief, shown by the database now serving, is true of it"
        else:
            assert rid not in ids and not any(m.kind == "put" and m.data.rid == rid and lands_now(after, m)
                                              for m in after.wire), \
                "S2m: a request believed never to land can land in the database now serving"
    looked = next((x for token, x, _ in before.asks if msg is not None and token == msg.token), None)
    if c.held and msg is not None and msg.kind == "unknown" and looked is not None:
        # Rule 5: unknown_request is final only because every copy carries the old mark and is refused.
        assert not any(m.kind == "put" and m.data.rid == looked and m.mark == after.mark for m in before.wire), \
            "rule 5: unknown_request taken as final while a copy with the mark is out"
    new = [m for m in after.wire if m not in before.wire and m.kind == "put" and not event.startswith("duplicate")]
    if c.held and new and event != "crash":
        # Rule 5: sent again only once the lookup, asked under the new mark, said unknown_request for it.
        asked = next((x for token, x, _ in before.asks if msg is not None and token == msg.token), None)
        assert (msg is not None and msg.kind == "unknown" and msg.mark == d.synced and not d.held
                and all(m.data.rid == asked for m in new)), \
            "rule 5: a request held back after a sync is sent again only once the lookup settled it"
    for m in new:
        if m.mark is not None and m.mark == after.mark and m.data.expected <= after.history[-1].revision:
            # Rule 2: a revision goes with the mark of the answer it was read in; rule 5: sent again
            # only on the node as it was.
            assert at(after, m.data.expected) == m.data.was, \
                "restore: a write sent with the new mark names a revision the client never read under it"
    if d.phase == "dead" and c.phase != "dead" and event != "crash":
        assert after.purged or msg is not None and msg.kind in ("404", "norev", "found", "replay"), \
            "restore: dead only on a purge"
    # D6 after a restore too (the M1r4 review): a step that decides on a head merges from our own write when
    # the database now serving holds one at the request's If-Match, never taking it for a peer's. Not the
    # fallback's adopt, nor a review of an outcome unknown: neither merges.
    if (msg is not None and msg.kind in ("read", "unknown") and c.attempt is not None and event != "crash"
            and c.phase in ("checking", "looking") and d.phase in ("idle", "refused", "merging", "review", "handoff")
            and d.result != Review("unresolved") and not (c.outcome is None and c.unresolved and not c.held)):
        sent = dict(after.requests)
        ours = [r for r, rid in after.landed if sent[rid].expected == c.attempt.expected]
        base = c.attempt.was if c.held and d.outcome == (c.attempt.rid, None) else c.base
        assert not ours or base.revision == ours[0], \
            "D6: after a restore, our own write the database now serving holds is the base, never merged as a peer's"
    # What the restore paths reached, counted (rule 5's three ends and rule 4's drop).
    if d.synced != c.synced and d.outcome != c.outcome and d.outcome and d.outcome[1] is not None:
        RESTORES["a replay showing the new mark: it landed, the backup held it"] += 1
    if msg is not None and msg.mark is not None and msg.mark in c.left:
        RESTORES["an answer of the old database dropped"] += 1
    if c.held and not d.held and event != "crash":
        RESTORES["sent again as it was" if new else "found: the backup held it" if d.outcome and d.outcome[1]
                 else "lost to the restore: decided" if d.outcome is None or d.phase != c.phase else
                 "settled otherwise"] += 1


def quiet_while_due(before, event, after):
    """While a sync is due the Note sends nothing but the sync's read (round 4): a proxy's duplicate is not
    the client's. The step whose read decides the sync sends what the decision asks."""
    if before.client.suspect is not None and after.client.suspect is not None and not event.startswith("duplicate"):
        sent = [m for m in after.wire if m not in before.wire and m.kind in REQUESTS and m.token != SYNC]
        assert not sent, f"upload: {event} sent {sent[0].kind} while a sync was due"


def check(before, event, after):
    """Independent safety and precision checks on every explored transition."""
    quiet_while_due(before, event, after)
    if before.restored or after.restored:
        return restore_check(before, event, after)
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
        # The oracle's merge, from the true base, the head the server answered and the latest save.
        merged = merge(true_base(after, c.attempt), c.doc(), after.read, oracle_ack(after, c.tags))
        if d.phase == "review":
            assert isinstance(merged, Review) and d.doc() == c.doc(), "upload: an apply reviews only a conflict"
        else:
            assert (not isinstance(merged, Review) and (d.local, d.title) == (merged.text, merged.title)
                    and (c.tags is None or d.tags == merged.tags)), "upload: apply writes the merge"
            assert d.base == after.read and d.generation == c.generation + 1, "upload: apply takes the head"
        if c.tags is None:
            assert d.tags is None, "upload: apply keeps an omitted tags property omitted"
    elif event == "crash":
        assert (d.local, d.title, d.tags) == (c.local, c.title, c.tags), "upload: a crash keeps the saved file"
    else:
        assert (d.local, d.title, d.generation) == (c.local, c.title, c.generation), \
            "upload: only a save or an apply changes the local copy"
        assert d.tags == c.tags, "upload: response cannot overwrite saved tags"
    assert d.base in after.history and d.base.revision >= c.base.revision or event == "crash", \
        "upload: the base is a server revision and never moves back"
    assert d.base in after.history and d.base.state != "trashed", "upload: a trashed head is never a base"
    msg = None
    if event.startswith("deliver "):
        msg = next(m for m in before.wire if m.token == int(event.split()[1]))
    aside = msg is not None and (msg.token == SYNC or unjudged(c, msg))  # the sync's read, or set aside
    acted = msg is not None and not aside and msg.token == c.token and c.phase in LIVE and c.attempt is not None
    kind = server_kind(after)
    # A late applied answer or replay for a given-up ID settles it (N5), whatever token it answers.
    # An applied answer for an ID the client records, by any copy (E1), or any replay of a purged
    # node (E3), is taken whatever token carried it.
    recorded = ({g[0] for g in c.given_up} | ({c.attempt.rid} if c.attempt else set())
                | ({c.outcome[0]} if c.phase in RECORDS and c.outcome else set()))
    late = (msg is not None and not aside and not acted and msg.kind in ("ok", "replay")
            and c.phase not in ("dead", "stopped")
            and (msg.rid in recorded or msg.kind == "replay" and msg.data[1] is None))
    if d.base != c.base and event not in ("apply", "crash"):
        assert acted or late, "upload: only an answer moves the base"
        if late:
            DECISIONS[kind, "applied late"] += 1
            r = msg.data.revision if msg.kind == "ok" else msg.data[0]
            assert (r, msg.rid) in after.landed and d.base == at(after, r), "upload: a late applied answer is our write"
        elif msg.kind == "ok":
            DECISIONS[kind, "applied"] += 1
            assert d.base == msg.data == at(after, msg.data.revision) and d.base.text == c.attempt.text, \
                "upload: an applied answer is the base"
        elif msg.kind == "replay":
            DECISIONS[kind, "replayed"] += 1
            r, node = msg.data
            assert node.revision == r and d.base == at(after, r), "upload: a replay at the head is our write"
        elif msg.kind == "rev":
            assert d.base == true_base(after, c.attempt), "upload: only our write's copy becomes the true base"
        else:
            # A head read, or a lookup's answer that closes rule 9 on the head it read first.
            assert msg.kind in ("read", "unknown") and d.base == after.read, \
                "upload: a read moves the base only to the head"
    if msg and not acted and not late:
        # Its mark is read all the same (M1r2): a sync falls due, or its read settles which mark is synced to.
        assert replace(c, synced=d.synced, left=d.left, suspect=d.suspect, sync_sends=d.sync_sends,
                       sync_stalled=d.sync_stalled, sync_round=d.sync_round) == d, \
            "upload: a retired token's answer changes nothing"
    if c.attempt and d.attempt and event != "crash":
        # Unless it is retired, refused, and a given-up request known to have landed is recovered (E2).
        recovered = acted and msg.kind in REFUSED and d.attempt in c.kept and d.outcome[0] == d.attempt.rid
        assert d.attempt == c.attempt or recovered, "upload: the frozen attempt never changes"
    assert (d.attempt is not None) == (d.phase in OPEN + ("handoff", "merging", "review")), \
        "upload: an attempt is held while open and kept in a record"
    # Only while the outcome is open: once our write is known to have landed, "may have landed" is moot.
    if d.phase in OPEN and d.phase != "waiting" and not (d.outcome and d.outcome[1] is not None):
        assert d.unresolved == after.unsure, \
            "upload: unresolved exactly when a send is unsettled on the wire, or a restart lost what was known"
    if event in ("recover", "crash") and d.attempt:
        assert d.unresolved or after.first == "get" and not after.put, \
            "upload: a restart marks a frozen attempt unresolved, unless only rule 1's read went out"
    if event == "resume":
        assert d.sends == 1, "upload: a resume resets the count"
    assert after.spent <= ATTEMPT_BUDGET, "upload: the budget bounds requests between resumes"
    if acted and msg.kind == "401":
        assert (d.phase, d.result, d.attempt) == ("stalled", "401", c.attempt), "upload: a 401 stalls, frozen"
    if d.phase == "stalled":
        assert d.result in ("budget", "401"), "upload: a stall records why"
        if d.result == "401" and c.phase != "stalled" and event != "crash":
            assert msg and msg.kind == "401", "upload: only a 401 stalls for authentication"
    if d.phase == "refused":
        assert d.refused and held(d, d.refused), \
            "upload: refused holds only while the latest save is the refused request"
    # The client's own requests: a proxy's duplicate is not one.
    new = [m for m in after.wire if m not in before.wire and m.kind in REQUESTS and m.token != SYNC
           and not event.startswith("duplicate")]
    if before.dead and event != "crash":
        assert d.phase == "dead" and not new, "upload: a dead ID gets no request and stays dead"
    for m in new:
        if m.kind == "put":
            assert m.data.expected in before.seen, "S3: a write of ours names a base the client has seen"
            # A crash that lost the refusal's record sends the request again, as create does: the
            # ghosts of what the client took go back with it.
            gone = after.abandoned if event == "crash" else before.abandoned
            assert m.data.rid not in gone, "upload: a given-up ID is never sent again"
        if m.kind == "lookup" and not m.data.startswith("q"):
            assert m.data in before.abandoned, "upload: a lookup asks only about a given-up ID"
        if m.kind == "lookup" and m.data.startswith("q"):
            assert c.fresh or event == "crash", "upload: a probe only on a fresh flag, before the first write"
        if m.kind == "put" and m.data.expected <= after.history[-1].revision:
            assert at(after, m.data.expected).state != "trashed", "upload: never PUT to a trashed base"
    if acted and msg.kind in FAULTS + ("401",) and msg.data in ("get", "getrev"):
        assert all(m.kind == msg.data for m in new), "upload: a faulted read is read again, the same read"
    if d.error is not None and d.error != c.error:
        assert (msg and msg.kind == d.error or d.error == "404" and msg.kind in ("norev", "replay", "found")
                or (d.error, msg.kind) == ("request_id_reused", "reused")), \
            "upload: an error is recorded only from its answer"
    if acted and msg.kind in REFUSED:
        # Another copy may land yet, after an upgrade, or a proxy's duplicate: given up, always (D1),
        # unless a given-up ID at its If-Match is already known to have landed: then it never lands.
        assert any(g[0] == c.attempt.rid for g in d.given_up) or d.outcome and d.outcome[1] is not None, \
            "upload: a refused request is given up"
    assert all(g[1] == d.base.revision for g in d.given_up), \
        "upload: every given-up ID's If-Match is the base's revision, so none outlives a base advance (D2)"
    # A decision, from the base and the phase alone: the base moved, or a record began.
    sent = dict(after.requests)
    unsettled = {x for x in after.abandoned - after.known if sent[x].expected == c.base.revision}
    if d.base != c.base and event != "crash" or d.phase in RECORDS and c.phase not in RECORDS:
        allowed = unsettled & after.uncovered if d.phase == "review" else set()
        assert unsettled <= allowed, \
            "Rule 9: no merge, adopt, rebase or hand-off while an ID given up at the base is unsettled"
    # D2, from the ghosts: no given-up ID the client was not shown settled is below the base.
    assert all(sent[x].expected >= d.base.revision for x in after.abandoned - after.known) or event == "crash", \
        "upload: no given-up ID outlives a base advance (D2)"
    # E1: the client never rests refused for a request whose applied answer it was shown.
    if d.phase == "refused":
        assert d.refused.rid not in after.shown, "upload: a refused request was not applied, as far as the client was told"
    # E2: no resting node keeps a given-up ID known to have landed; unsettled, none it was shown land.
    if d.phase in ("idle", "refused"):
        assert not any(isinstance(g[3], int) for g in d.given_up), \
            "upload: no resting state holds a given-up ID known to have landed"
    # G6: a given-up request is a record's request only for its own outcome.
    if d.attempt is not None and d.attempt.rid in after.abandoned:
        assert d.outcome is not None and d.outcome[0] == d.attempt.rid, \
            "upload: a given-up request is the request only of its own recovery (G6)"
    # E5: a record learns from a late answer and stays (a purge aside).
    if late and c.phase in RECORDS and not (msg.kind == "replay" and msg.data[1] is None):
        assert d.phase == c.phase, "upload: a record learns from a late answer and stays (E5)"
        if d.phase == "review":
            REVIEWS[kind, f"learnt, {d.result.reason}"] += 1
            # H1: an uncertain review says settled; a real conflict, reached only by Decide, keeps its reason.
            unsure = c.result in (Review("unresolved"), Review("settled"))
            assert d.result == (Review("settled") if unsure else c.result), \
                "upload: a review learning a late answer says settled, deciding nothing (H1)"
    # H1, from the ghosts: no unresolved review once any outcome it waited on was shown to land: one
    # write at e settles them all (D2), so the review has learnt it and says settled.
    if d.phase == "review" and d.result == Review("unresolved"):
        waited = {after.attempt} | at_e(after, after.attempt) & after.abandoned
        assert not waited & after.shown, "upload: no unresolved review once an outcome it waited on was shown"
    # H1: a settled review decides nothing; what it learnt is ground truth: the write that landed,
    # and its base that write's revision as stored, or e while only its landing is known.
    if d.phase == "review" and d.result == Review("settled"):
        rid, r = d.outcome
        assert (r, rid) in after.landed, "upload: a settled review records the write of ours that landed"
        assert d.base in (at(after, r), at(after, sent[rid].expected)), \
            "upload: a settled review's base is that write as stored, or e while only its landing is known"
    # H2, from the ghosts: the client never sends a request on its own while it was told of a refusal
    # of its latest save, unless the user saved or retried since. And Refused never rests where the
    # client can prove the base equals the latest save: its tags by effective_tags with the
    # acknowledgment. Where it cannot (tags it cannot fold, no acknowledgment), it stays Refused, and
    # a retry sends an identical write: accepted.
    if after.barred:
        assert not any(m.kind == "put" for m in new), \
            "upload: no write is sent while a refusal of the latest save stands, without a save or retry"
    if d.phase == "refused":
        provable = (d.local == d.base.text and d.title == d.base.title and d.base.tags is not None
                    and effective_tags(d.tags, d.base.tags, d.tag_ack) == d.base.tags)
        assert not provable, "upload: Refused is moot once the client can prove the base equals the latest save"
    if d.state == "unsettled":
        at_base = {x for x in after.abandoned if sent[x].expected == d.base.revision}
        assert not at_base & after.shown, "upload: unsettled only while no given-up copy was shown to land"
    if acted and msg.kind == "unknown" and c.phase == "looking":
        asked = next(x for token, x, _ in before.asks if token == msg.token)
        if asked not in {g[0] for g in d.given_up} and not (d.outcome and d.outcome[1] is not None):
            assert (msg.token, asked, True) in before.asks, \
                "Rule 9: unknown_request is final only if asked after a head read past its If-Match"
    if d.state == "clean" and not after.peers:
        assert after.history[-1].text == d.local, "upload: clean means the server holds the local prose"
        # The file's tags as the server would store them: ground truth, not the client's acknowledgment.
        assert server_tags(d.tags, d.base.tags) == after.history[-1].tags, "upload: clean includes tags"
    if d.tag_ack is not None:
        assert server_tags(d.tag_ack[0]) == d.tag_ack[1], "upload: an acknowledgment is the server's own folding"
    if d.state == "clean":
        # A delayed local request must no longer be able to change the head.
        assert all(m.kind != "put" or not lands(after, m) for m in after.wire), \
            "upload: in clean, no PUT on the wire can still land"
        assert not after.dead, "upload: a dead ID is never clean"
    if after.purged and not before.purged:
        gone, last = after.history[-1], after.history[-2]
        assert (gone.state, last.state, gone.revision) == ("purged", "trashed", last.revision + 1), \
            "upload: only a trashed node is purged, at its revision + 1"
    # Slice 10's properties, named as in the server's plan.
    replies = [m for m in after.wire if m not in before.wire and m.kind not in REQUESTS]
    if replies and replies[0].kind in ("400", "404", "409", "413", "stale"):
        assert after.stamps == before.stamps, "Rule 2: a refusal stores nothing"
    ids = [rid for _, rid in after.landed]
    assert len(ids) == len(set(ids)), "S1: no request changes the server twice"
    assert all((r, rid) in after.landed for rid, r in after.stamps), "S1: an ID is kept on the change it made"
    if event.startswith("deliver") and d.outcome != c.outcome and d.outcome is not None:
        rid, r = d.outcome
        if r is None:
            assert msg.echo, "S5: a refusal or a 412 is final only with the echo"
        assert (r, rid) in after.landed if r is not None else rid not in ids, "S2: a final belief is true"
    assert not any(rid in after.never for rid in ids), "S2: an ID believed never to land never does"
    for r, rid in after.landed - before.landed:
        a = next(x for i, x in after.requests if i == rid)
        assert a.expected in before.seen, "S3: a write of ours that applies names a base the client has seen"
    sent = [rid for rid, _ in after.requests]
    assert len(sent) == len(set(sent)), "upload: an ID is never sent with two different requests"
    if d.attempt is not None and d.covered:
        assert d.attempt.rid not in after.uncovered, "upload: the covered mark is honest: every send went out on a set flag"
    if d.outcome != c.outcome and d.outcome is not None and d.outcome[1] is None:
        assert c.covered, "upload: a final belief is held only for a covered request"
    assert not any(m.kind == "reused" for m in replies), "upload: the client never causes request_id_reused"
    if d.phase == "review" and c.phase != "review" and after.modern and not uncertain(after):
        assert d.result.reason in MERGE_REVIEWS, "upload: with the echo, a review is only a merge conflict"
    if acted and c.phase in READS.values() and msg.kind not in FAULTS + ("401",):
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

    # A lost answer: the same request again, with the same ID, is replayed.
    w = trace(*start, "serve 1", "drop 1", "save B", "recover", "serve 2", "deliver 2", "dispatch")
    a = w.client.attempt
    assert (a.generation, a.text, a.expected, a.rid) == (2, "B", 8, "r2") and w.history[-1].revision == 8

    w = trace(*start, "save original", "serve 1", "deliver 1")
    assert w.client.local == INITIAL.text and w.client.state == "pending"

    w = trace(*start, "save B", "serve 1")
    duplicate = w.wire[0]
    w = step(step(w, "deliver 1"), "dispatch")
    w = replace(w, wire=w.wire + (duplicate,))
    assert step(w, "deliver 1").client == w.client

    # Two copies of one request: one applies, the other is replayed.
    w = trace(*start, "recover", "serve 1", "serve 2", "deliver 2")
    assert len(w.history) == 2 and w.client.state == "clean" and w.wire[0].kind == "ok"


def check_recovery(w, settled, bounds=DRAIN):
    """Stop new edits and faults. Deliver oldest messages first, recovering losses."""
    path = set()
    while w not in settled:
        assert w not in path, "Recovery loop after connectivity returned"
        path.add(w)
        if w.wire:
            msg = w.wire[0]
            verb = "serve" if msg.kind in REQUESTS else "deliver"
            event = f"{verb} {msg.token}"
        elif w.client.sync_stalled and w.strips:
            break            # the mark cannot be read through this proxy: the sync stalls, for the person (S2-C)
        elif w.client.sync_stalled:
            event = "resume sync"
        elif w.client.suspect is not None:
            event = "sync"   # a sync due: its read first
        elif w.client.state == "pending":
            event = "dispatch"
        elif w.client.state in LIVE:
            event = "recover"
        elif w.client.state == "stalled":
            event = "resume"
        elif w.client.state == "merging":
            event = "apply"
        elif w.client.state == "review" and w.client.result == Review("settled"):
            event = "recheck"  # a settled review decided nothing: the re-check decides, as the oracle says (H1)
        else:
            assert w.client.state in ENDS, f"upload: recovery stopped in {w.client.state}"
            break
        assert len(path) <= RECOVERY_BOUND, f"Recovery exceeded {RECOVERY_BOUND} steps"
        w = step(w, event, bounds)
    settled.update(path)


PARENTED = INITIAL._replace(parent=HOME)
# Tags kept in the file, or omitted; and a base under a parent folder.
BASES = (World(), World(client=Client(tags=None)), World(client=Client(base=PARENTED), history=(PARENTED,)))
# With the ID: the flag set, as after an earlier write; and a fresh client, which probes.
FRESH = World(client=Client(keeps=False, fresh=True), evidence=False)
SEEDS = BASES + (FRESH,)
# Without it: the flag clear, as after an earlier write, and a fresh client; every such run may upgrade.
OLD = tuple(replace(w, modern=False, mark=None, client=replace(w.client, keeps=False, mark=None, synced=None),
                    evidence=False) for w in SEEDS)


def midflight(events, start):
    w = start
    for event in events:
        if event.startswith("duplicate "):
            # A proxy sends a PUT of ours again: a copy on the wire the client never sent.
            rid = event.split()[1]
            sent = dict(w.requests)[rid]
            w = replace(w, wire=w.wire + (Message("put", -int(rid[1:]), sent, mark=sent.mark),))
            continue
        w = step(w, event, Bounds(peers=2, loosen=True))
    return w


GIVEN_UP = ("save huge", "dispatch", "recover", "serve 2", "deliver 2")  # the old build's 413, a copy still out
OLD_CLEAR = World(modern=False, mark=None, client=Client(keeps=False, mark=None, synced=None), evidence=False)
# Mid-flight: a resend of a write that landed, under a later head; fetching
# our write's copy; checking after a final 412; one request from the budget;
# omitted tags; and, without the ID, checking after a lost answer, a resend
# of unprovable tags, and a given-up replace landed after the upgrade (N2).
# Built when explored, not on import, so a broken
# check fails the exploration, not every importer.
MIDFLIGHT = (
    (("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover"), World()),
    (("tags future", "dispatch", "serve 1", "drop 1", "peer tags", "recover", "serve 2", "deliver 2"), World()),
    (("save A", "dispatch", "peer A", "serve 1", "deliver 1"), World()),
    (("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2", "busy 3", "deliver 3"), World()),
    (("save A", "dispatch", "serve 1", "drop 1", "peer tags", "recover"), World(client=Client(tags=None))),
    (("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2", "deliver 2"),
     OLD_CLEAR),
    (("tags future", "dispatch", "serve 1", "drop 1", "recover"), OLD_CLEAR),
    # N2: a replace refused by the old build while a copy was out, given up; after the upgrade
    # the copy lands, the flag is set elsewhere, and the successor's echoed 412 is answered.
    (GIVEN_UP + ("save A", "upgrade", "serve 1", "drop 1", "elsewhere", "dispatch", "serve 3", "deliver 3"), OLD_CLEAR),
)
# Round 9: the given-up IDs, each seed just before the step the fifth review found wrong.
GIVEN_UP_SEEDS = (
    # N2 with the given-up write's 200 kept on the wire, late.
    (GIVEN_UP + ("save A", "upgrade", "serve 1", "elsewhere", "dispatch", "serve 3", "deliver 3"), OLD_CLEAR),
    # The same, with the successor's tags another set: its copy is the base, never an acknowledgment.
    (GIVEN_UP + ("save A", "tags home", "upgrade", "serve 1", "drop 1", "elsewhere", "dispatch", "serve 3",
                 "deliver 3"), OLD_CLEAR),
    # The given-up write's 200 late while an uncovered successor, its send unresolved, is out.
    (GIVEN_UP + ("save A", "upgrade", "serve 1", "dispatch", "crash 3", "deliver 3"), OLD_CLEAR),
    # Rule 9 for an uncovered successor whose every send was answered (the review's F5).
    (("save huge", "title Mine", "dispatch", "recover", "serve 2", "deliver 2", "title Note", "upgrade", "serve 1",
      "drop 1", "dispatch", "serve 3", "deliver 3"), OLD_CLEAR),
    # A proxy's duplicate of the given-up write, on the wire after its first copy landed: a late replay.
    (GIVEN_UP + ("save A", "upgrade", "serve 1", "drop 1", "duplicate r1"), OLD_CLEAR),
    # Two IDs given up at 7, every send answered (D1), and a save pending.
    (("save huge", "dispatch", "serve 1", "deliver 1", "save kind", "dispatch", "serve 2", "deliver 2", "save A"),
     World()),
    # The user reverts after the refusal: unsettled, a copy still out (D6).
    (GIVEN_UP + ("save original",), OLD_CLEAR),
    # Refused, a copy out, landing after the upgrade: its 200 arrives while Refused.
    (GIVEN_UP + ("upgrade", "serve 1"), OLD_CLEAR),
    # Two uncovered IDs given up, both asked after the upgrade, in turn.
    (("save huge", "dispatch", "serve 1", "deliver 1", "save kind", "dispatch", "serve 2", "deliver 2", "save A",
      "peer peer", "upgrade", "dispatch", "serve 3", "deliver 3", "serve 4", "deliver 4"), OLD_CLEAR),
    # Covered: two IDs given up on the modern server; a looser deploy lands the first, its 200 kept.
    (("save huge", "dispatch", "recover", "serve 2", "deliver 2", "save kind", "dispatch", "serve 3", "deliver 3",
      "save A", "loosen", "serve 1"), World()),
    # The old build applies copy 1, unstamped; copy 2's 412 and a newer save make the fallback
    # review; copy 1's 200 is still on its way, for the review to learn (E5).
    (("save A", "dispatch", "recover", "serve 1", "serve 2", "deliver 2", "save B", "serve 3", "deliver 3"),
     OLD_CLEAR),
    # Reading our write's copy while an earlier copy's 200 is still on its way (E1).
    (("save A", "dispatch", "recover", "serve 1", "peer peer", "serve 2", "deliver 2"), World()),
    # Two IDs given up; the newer lands after a looser deploy and a proxy's second copy of it is
    # replayed at rest: the recovery is that request's, not the older one's (the review's witness).
    (("save kind", "dispatch", "serve 1", "deliver 1", "save huge", "dispatch", "serve 2", "deliver 2", "save A",
      "loosen", "duplicate r2", "serve -2", "drop -2", "duplicate r2"), World()),
    # The server session's four IDs: x1's tag edit merged into x2; x2 given up, landing after a looser
    # deploy, its 200 late; a peer removes the tag; x3 is out. x1's edit must not come back.
    (("tags home", "peer peer", "dispatch", "serve 1", "deliver 1", "serve 2", "deliver 2", "apply", "save huge",
      "dispatch", "recover", "serve 4", "deliver 4", "save B", "loosen", "serve 3", "peer tags clear", "dispatch"),
     World()),
    # Round 13. Two kept requests of different tags, both 413; the older lands after a looser deploy,
    # its 200 on its way at rest: an acknowledgment only from that request's own tags (D4, H3).
    (("tags home", "save huge", "dispatch", "recover", "serve 2", "deliver 2", "tags future", "dispatch", "serve 3",
      "deliver 3", "loosen", "serve 1"), World()),
    # Two 413s that differ only in title; the older lands: its prose is the save's, its title is not,
    # so Refused stays (H2).
    (("save huge", "dispatch", "recover", "serve 2", "deliver 2", "title Mine", "dispatch", "serve 3", "deliver 3",
      "loosen", "serve 1"), World()),
)


def midflight_seeds():
    return tuple(midflight(events, start) for events, start in MIDFLIGHT)


# M1r2: a backup, then `techo restore` from it, a fresh mark. Each seed before the restore: the backup
# at the start; the server review's case, a backup holding our write whose answer was lost (it must
# not be called lost, nor its edit applied twice); our write answered after the backup, so the restore
# loses the base; a 412's head read out; a given-up ID with its successor out.
RESTORE_SEEDS = (
    ((), World()),
    # S1-A (the M1r2 review, round 3): our write landed after the backup, its 200 delayed, a copy out. The
    # restore refuses the copy, a sync falls due, then the 200 of the replaced database arrives.
    (("backup", "save A", "dispatch", "serve 1", "recover"), World()),
    (("save A", "dispatch", "serve 1", "drop 1", "backup"), World()),
    (("backup", "save A", "dispatch", "serve 1", "deliver 1", "save B"), World()),
    (("backup", "save A", "dispatch", "peer peer", "serve 1", "deliver 1"), World()),
    (("save kind", "dispatch", "serve 1", "deliver 1", "save A", "backup", "dispatch"), World()),
)
RESTORE = Bounds(peers=1, restores=1)   # refusable: a retry after a refusal meets the old mark too (round 2, S3-2)


def restore_seeds():
    w0 = []
    for events, start in RESTORE_SEEDS:
        w = start
        for event in events:
            w = step(w, event, Bounds(peers=1, restores=1))
        w0.append(w)
    return tuple(w0)


# A record (merging, review, handoff) decided on a head the restore undoes, a copy of its request still
# out: the M1r2 review's case. A peer's title, prose or move before the backup is restored; one more
# peer action after it.
RECORD_SEEDS = tuple(("backup", "save A", "dispatch", "recover", f"peer {p}", "serve 2", "deliver 2", "serve 3",
                      "deliver 3") for p in ("title", "peer", "move"))
RECORDS_RESTORE = Bounds(peers=2, refusable=False, restores=1)


def record_seeds():
    w0 = []
    for events in RECORD_SEEDS:
        w = World()
        for event in events:
            w = step(w, event, RECORDS_RESTORE)
        w0.append(w)
    return tuple(w0)


# The first mark (M1r2): an install from before the mark, its base held with none, on a server that shows
# one; with no mark met yet, and with one met already (on another Note's answer). A backup taken first, for
# the restore's run.
BEFORE = (World(client=Client(mark=None, synced=None)), World(client=Client(mark=None, synced=0)))
BEFORE_RESTORE = Bounds(peers=1, refusable=False, restores=1)


def before_seeds():
    """Each install, and one refused with its base still unmarked: its save sent with no mark (none held),
    the refusal set aside until the sync's read gave the first mark, then taken from the copy sent again.
    Its retry reads the node first (rule 1)."""
    w = BEFORE[0]
    for event in ("save kind", "dispatch", "serve 1", "deliver 1", "sync", "serve 0", "deliver 0", "recover",
                  "serve 2", "deliver 2"):
        w = step(w, event, FULL)
    assert (w.client.phase, w.client.mark, w.client.synced) == ("refused", None, 0)
    return BEFORE + (w,)


def before_restore_seeds():
    """Each install, the backup taken; then both sides of the restore, either order (M1r2's review, round
    2): a copy answered before it, one still to serve after it, for a client holding the mark and one
    holding none yet."""
    seeds = tuple(step(w, "backup", BEFORE_RESTORE) for w in BEFORE)
    for start in (World(), BEFORE[0]):
        w = start
        for event in ("backup", "save A", "dispatch", "recover", "serve 1", "restore"):
            w = step(w, event, BEFORE_RESTORE)
        seeds += (w,)
    return seeds


# Rule 5's finality: two copies with the old mark; the first's refusal brings the sync, whose read holds the
# request; its lookup releases it, and it goes again with the new mark; the second old copy is then refused
# under the mark synced to. Its answer must hold nothing again: a lookup asked then would say
# unknown_request while the new copy is out (the check in restore_check). The M1r2 review, round 2 (S2-D).
LATE_REFUSAL = ("backup", "save A", "dispatch", "recover", "restore", "serve 1", "deliver 1", "sync", "serve 0",
                "deliver 0", "serve 3", "deliver 3", "serve 4", "deliver 4", "resume", "serve 2")
LATE_REFUSAL_BOUNDS = Bounds(peers=0, refusable=False, edits=False, restores=1)


def late_refusal_seeds():
    w = World()
    for event in LATE_REFUSAL:
        w = step(w, event, Bounds(peers=1, restores=1))
    return (w,)


# Round 3 (S2-C, S3-3): a proxy strips Techo-Mark from the sync's read only, or from every answer, after the
# client learnt a mark. A write out across a restore: the sync's reads show no mark, and the sync stalls,
# visibly, with nothing settled meanwhile.
STRIPS = Bounds(peers=0, refusable=False, restores=1)


def strip_seeds():
    seeds = ()
    for strips in ("sync", "all"):
        w = replace(World(), strips=strips)
        for event in ("backup", "save A", "dispatch"):
            w = step(w, event, STRIPS)
        seeds += (w,)
    return seeds


def given_up_seeds():
    return tuple(midflight(events, start) for events, start in GIVEN_UP_SEEDS)


# M1r4: a hold interrupted (restore-mark.md). A request held after a restore (rule 5), its node's read out,
# or its lookup, met by what is not one of the hold's own answers: a timeout, every fault (a 401 among
# them), a save of each field, a crash, and a second restore from the same backup. Each leaves it held and
# starts the hold again from its read; the drains carry each to its end.
HOLD_EVENTS = ("backup", "save A", "dispatch", "restore", "serve 1", "deliver 1", "sync", "serve 0", "deliver 0")
HELD = Bounds(peers=0, refusable=False, restores=2)


def held_seeds():
    w = World()
    for event in HOLD_EVENTS:
        w = step(w, event, HELD)
    looking = step(step(w, "serve 2", HELD), "deliver 2", HELD)
    assert [(s.client.phase, s.client.held) for s in (w, looking)] == [("checking", True), ("looking", True)]
    return (w, looking)


def explore(depth, bounds, seeds=SEEDS):
    DECISIONS.clear()
    REVIEWS.clear()
    RESTORES.clear()
    seeds = seeds() if callable(seeds) else seeds
    queue = deque((s, 0) for s in seeds)
    parents = {s: None for s in seeds}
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
                raise AssertionError(f"Counterexample ({error}), from seed {seeds.index(w)}: "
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
            raise AssertionError(f"{error}, from seed {seeds.index(w)}, after: " + " -> ".join(reversed(path)))
    reached = set(states) | {w.client.state for w in settled}
    return len(parents), transitions, reached, Counter(DECISIONS) + Counter(
        {("after the restore", k): n for k, n in RESTORES.items()}), Counter(REVIEWS)


STATES = {"clean", "pending", "refused", "review", "merging", "handoff", "stalled", "dead"} | set(LIVE)
PEERS2 = Bounds(peers=2, faults=False, refusable=False)
PEERS3 = Bounds(peers=3, faults=False, refusable=False)
EXPLORATIONS = (
    ("with the ID, every peer action, refusal and fault", 5, FULL, STATES, SEEDS),
    ("without the ID, every peer action, refusal and fault", 4, FULL, STATES - {"fetching", "looking"}, OLD),
    ("with the ID, two peer actions", 4, PEERS2, STATES - {"refused", "stalled", "fetching", "looking"}, SEEDS),
    ("without the ID, two peer actions", 4, PEERS2, STATES - {"refused", "stalled", "fetching", "looking"}, OLD),
    ("with the ID, three peer actions", 3, PEERS3,
     STATES - {"refused", "stalled", "fetching", "looking", "dead", "merging"}, SEEDS),
    ("without the ID, three peer actions", 3, PEERS3,
     STATES - {"refused", "stalled", "fetching", "looking", "dead", "merging"}, OLD),
    ("mid-flight, two peer actions and every fault", 4, Bounds(peers=2, refusable=False),
     STATES - {"refused", "probing"}, midflight_seeds),
    ("given-up IDs mid-flight, two peer actions and every fault", 3,
     Bounds(peers=2, loosen=True, duplicate=True),
     (STATES - {"probing", "refused"}) | {"unsettled"}, given_up_seeds),
    ("a backup and a restore, one peer action, refusal and every fault", 4, RESTORE,
     STATES - {"probing", "stalled"}, restore_seeds),
    ("records across a restore, a peer action each side and every fault", 5, RECORDS_RESTORE,
     STATES - {"refused", "probing"}, record_seeds),
    ("a late refusal of an old copy after the hold released its request, every fault", 5, LATE_REFUSAL_BOUNDS,
     {"waiting", "stalled", "clean"}, late_refusal_seeds),
    ("an install from before the mark, every peer action, refusal and fault", 5, FULL,
     STATES - {"probing"}, before_seeds),
    ("an install from before the mark, a backup and a restore, both sides of it in either order, one peer "
     "action and every fault", 5, BEFORE_RESTORE, STATES - {"refused", "probing"}, before_restore_seeds),
    ("a proxy that strips the mark from the sync's read, or from every answer, across a restore, every fault",
     7, STRIPS, {"waiting"}, strip_seeds),
    ("a hold met by a timeout, every fault, a save, a crash or a second restore", 6, HELD,
     {"checking", "looking", "stalled", "waiting", "clean", "pending"}, held_seeds),
)


def summary(counter):
    kinds = sorted({k for k, _ in counter})
    return "; ".join(f"{k}: " + ", ".join(f"{n:,} {what}" for (s, what), n in sorted(counter.items()) if s == k)
                     for k in kinds) or "none"


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are enabled.")
    scenarios()
    print("Five named scenarios passed.")
    for label, depth, bounds, expected, seeds in EXPLORATIONS:
        states, steps, reached, decisions, reviews = explore(depth, bounds, seeds)
        assert reached >= expected, f"{label}: reached {sorted(reached)}"
        print(f"{label[0].upper() + label[1:]}, depth {depth}: {states:,} distinct states, "
              f"{steps:,} transitions; all checks passed.")
        restored = Counter({k: n for k, n in decisions.items() if k[0] == "after the restore"})
        print(f"  Decisions, each as the oracle says: {summary(decisions - restored)}.")
        print(f"  Reviews by reason: {summary(reviews)}.")
        if restored:
            print(f"  After the restore, each held to the mark's checks: {summary(restored)}.")
    print(f"Recovery reached clean, unsettled, refused, review, handoff, dead or stopped from every explored state, "
          f"within {RECOVERY_BOUND} steps. Attempt budget {ATTEMPT_BUDGET} requests between resumes.")
    print(f"Bounds: one Note, from kept tags, omitted tags and a parent folder with the flag set (clear "
          f"without the ID), and a fresh client, on a server with the ID and one without, which may be "
          f"upgraded once; "
          + "; ".join(f"{b.peers} peer action{'s' * (b.peers > 1)} to depth {d}" for _, d, b, _, _ in EXPLORATIONS[:6:2])
          + f"; {len(MIDFLIGHT)} mid-flight seeds with 2 peer actions to depth {EXPLORATIONS[6][1]}"
          + f"; {len(GIVEN_UP_SEEDS)} given-up seeds with 2 peer actions, refused saves, a proxy's duplicates and "
          f"a looser deploy of the new build to depth {EXPLORATIONS[7][1]}"
          + f"; {len(RESTORE_SEEDS)} restore seeds with a backup and one `techo restore`, 1 peer action, "
          f"refused saves and every fault to depth {EXPLORATIONS[8][1]}"
          + f"; {len(RECORD_SEEDS)} record seeds, a peer action before the backup is restored and one after, "
          f"with every fault, to depth {EXPLORATIONS[9][1]}"
          + f"; a late refusal of an old copy after the hold released its request, every fault, to depth "
          f"{EXPLORATIONS[10][1]}"
          + f"; {len(BEFORE)} seeds of an install from before the mark (none met yet, one met on another Note), "
          f"and one refused with its base still unmarked, with every peer action, refusal and fault to depth "
          f"{EXPLORATIONS[11][1]}, and the first two with a backup, one "
          f"restore, 1 peer action and every fault to depth {EXPLORATIONS[12][1]}, with 2 seeds more of both "
          f"sides of the restore, a copy answered before it and one served after, either order"
          + f"; 2 seeds of a request held after a restore, its node's read out and its lookup, with every fault, "
          f"saves, crashes and a second restore from the same backup to depth {EXPLORATIONS[14][1]}"
          + f"; a request is sent only while fewer than {WIRE} messages, requests and answers together, "
          f"are on the wire.")
