"""Offline Note creation model. Run with Python 3.10+ from any directory.

Slice 0c, round 5: every create carries a request ID (Techo-Request-Id), the
server's slice 10, at the pin 748a236 (there since 453cf48, slice 0g). A
lost answer is followed by the same create with the same ID: a server that
keeps the contract replays it if it landed. A create refused while a copy may be in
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
EMOJI = ("\u2764\ufe0f",)   # U+2764 U+FE0F: a tag the server refuses (400)
HUGE = "huge"    # stands for a body over 1 MiB (413)

REFUSED = ("400", "409", "413")  # this send was not applied: retire the create
# A create's answers a modern route echoes. An unechoed answer that one would echo clears the flag.
# Never cleared by a 401, 500, 503, 504, the router's own 404 or 405, or a 413: no echo on those may
# be the server's own limit, refused before any route (the server's draft guide, docs/api.md, "Request
# IDs", "The echo"). The route's own 413 carries the echo, which sets the flag as any echo does.
ECHOED = ("201", "replay", "412", "400", "409")
UNKNOWN = ("500", "504")         # may have committed: send the same create again
FAULTS = ("503", "500", "504")   # a read that failed: read again
ATTEMPT_BUDGET = 4               # requests for one frozen create before it stalls
SYNC = 0                         # the sync's read's token: one at a time, apart from the create's own requests
SYNC_BUDGET = ATTEMPT_BUDGET     # sync reads sent with no mark read before the sync stalls, for the person to resume
UNSHOWN = -1                     # a sync due with no mark shown: a 412 restored a proxy stripped
WIRE = 2                         # a request is sent only while fewer messages, requests and answers, are out
DEFAULTS = {"task": (("status", "TODO"),)}  # props a create answer fills in
READS = {"checking": "get", "fetching": "getrev", "looking": "lookup", "probing": "lookup"}
LIVE = ("creating",) + tuple(READS)
MERGE_REVIEWS = ("prose", "title", "normalization", "tag-cap")  # what a merge itself cannot decide
# M1r4: the hold's steps (rule 5), the node read again, then the lookup. Whatever meets a hold but its own
# answers (a timeout, a fault, a resume) leaves the create held and starts the hold again from its read:
# the hold sends nothing but reads and lookups, so going again is always safe.
HOLD = ("checking", "looking")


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
    # The restore mark (M1r2). On a create, the copy's Techo-Mark, None for none; on an answer, the
    # database's mark when it answered, None for an answer that shows none (restore-mark.md).
    mark: int | None = None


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
    given_up: tuple = ()               # per ID: (ID, parent, covered, landed: 1, None, or "unknown" when not final)
    outcome: tuple | None = None       # (ID, 1) made the node, or (ID, None) never will: only from an echo
    under: str | None = None           # the parent the create that made the node sent
    stage: str | None = None           # the live phase a stall resumes
    keeps: bool = True                 # durable: this server keeps slice 10's contract, as an earlier write showed
    fresh: bool = False                # durable: the flag never learnt, nothing sent to this server yet
    covered: bool = False              # the create record's mark: the flag set before its first send, and since
    # The restore mark (M1r2, restore-mark.md). Written only where it changes. A create names no
    # revision: it sends the mark of the last sync (rule 2), none before any answer showed one.
    synced: int | None = 0             # durable: the mark of the last sync (rule 3); None: none seen yet
    left: frozenset = frozenset()      # durable: marks synced away from: an answer showing one is late (rule 4)
    held: bool = False                 # durable: the frozen create is held back until the lookup settles it (rule 5)
    suspect: int | None = None         # durable: an answer showed this mark, not the one synced to: a sync is due,
                                       # and its own read decides (rule 3); None: none due
    bare: bool = False                 # durable: a copy of a create went out with no mark (none held yet)
    sync_sends: int = 0                # durable: the sync's reads sent since it fell due or was resumed
    sync_round: int = 0                # durable: the syncs that fell due; a read carries its own, and only an
                                       # answer to a read of the sync now due decides it (round 4)
    sync_stalled: str | None = None    # durable: why the sync stalled, for the person: "unanswered" (its reads, the
                                       # budget spent, got no answer that showed the mark) or "401"; None: not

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
        c = self
        if self.frozen is None:
            # A new freeze takes a new ID (rule 8), recorded with the create before it is
            # sent; on a fresh flag, a probe first: does this server keep the contract? Not on
            # one another Note's probe has set, though nothing is sent yet (M1a3).
            c = replace(self, frozen=self.local, rid=f"c{self.ids + 1}", ids=self.ids + 1, error=None,
                        unresolved=False, outcome=None, under=None, covered=True,
                        phase="probing" if self.fresh and not self.keeps else "creating")
        if c.phase == "probing" and not c.fresh:
            c = replace(c, phase="creating")  # the flag was learnt meanwhile, from another Note's answer
        if c.phase in READS:
            kind = READS[c.phase]
            # A probe asks about a fresh ID, never used; a lookup about the given-up ID next.
            asked = f"q{token}" if c.phase == "probing" else c.asking() if kind == "lookup" else None
            return (replace(c, serial=token, live=token, sends=sends),
                    Message(kind, token, self.uid, c.rid if kind == "lookup" else None, asked))
        # A create is covered only while every send of it went out on a set flag.
        c = replace(c, phase="creating", serial=token, live=token, sends=sends, result=None,
                    covered=c.covered and c.keeps, fresh=False,
                    **({"bare": True} if c.synced is None and not c.bare else {}))
        return c, Message("create", token, self.uid, c.frozen, c.rid, mark=c.synced)

    def asking(self):
        """The given-up ID rule 9 asks about next; then, held back after a sync,
        the frozen create's own (rule 5)."""
        pending = next((rid for rid, _, _, landed in self.given_up if landed is None), None)
        return pending if pending is not None else self.rid

    def judge_mark(self, msg):
        """The restore mark's rules 3 and 4 (restore-mark.md), before anything else,
        from the answer alone. None: the answer goes the way it always did,
        either because it shows the mark synced to or because it shows none (not
        covered). While a sync is due no answer settles anything, whatever mark
        it shows. An answer showing another mark, or the first, settles nothing:
        a sync is due, and its own read, sent after this answer, decides."""
        if msg.uid != self.uid:
            return None
        if self.suspect is not None:
            return self      # set aside while a sync is due: its request stays out, sent again or looked up
        if msg.mark is None and msg.kind == "restored":
            # A restored refusal that shows no mark (a proxy stripped it): a sign of a restore, or a late
            # copy's refusal, with no mark to tell them apart: a sync is due, and its read decides.
            return replace(self, suspect=UNSHOWN, sync_round=self.sync_round + 1)
        if msg.mark is None:
            return None
        if msg.mark in self.left:
            return self      # late, from the database a restore replaced: drop it (rule 4)
        if msg.mark != self.synced:
            # Another mark, or the first one met: this answer may be late, from a database a restore
            # replaced, so its mark is not taken. A sync is due (rule 3); the answer settles nothing.
            return replace(self, suspect=msg.mark, sync_round=self.sync_round + 1)
        # A create sends the mark synced to: a restored refusal showing it is a late copy's.
        return None if msg.kind != "restored" else self

    def synced_to(self):
        """Rule 5, on the Note, once the sync's read showed a restore (rule 3): a
        frozen create is held back, the node read again, then the lookup asked."""
        c = self
        if c.frozen is None or c.rid is None or c.phase not in LIVE + ("stalled",):
            return c         # nothing out: the next create carries the new mark
        # A given-up create found landed, its landing kept in `outcome` alone, is given up again to be asked
        # under the new mark (rule 5; the M1r4 review); its unknown_request is then not final.
        given_up = tuple(g[:3] + (None,) for g in c.given_up)
        if (c.outcome is not None and c.outcome[1] is not None and c.outcome[0] != c.rid
                and all(g[0] != c.outcome[0] for g in given_up)):
            given_up += ((c.outcome[0], c.under, False, None),)
        hold = dict(held=True, outcome=None, detail=None, live=None, given_up=given_up)
        if c.phase == "stalled":
            return replace(c, stage="checking", **hold)
        return replace(c, phase="checking", **hold)

    def synced_read(self, msg):
        """The sync's own read (rule 3), sent after the answer that showed another
        mark was received, so served after it: the mark it shows is the
        database's since. The mark synced to: that answer was late, made by a
        database a restore replaced: its mark is left. None held: the first
        mark, taken. Another: a restore, synced to. A fault, or a read that
        shows no mark, decides nothing: the read goes again while a sync is
        due, within its budget, then the sync stalls for the person. A 401 to
        it stalls the sync at once, shown as any 401 is (round 4)."""
        if msg.kind == "401" and self.suspect is not None:
            return replace(self, sync_stalled="401")
        if msg.kind != "mark" or self.suspect is None or msg.mark is None or msg.data != self.sync_round:
            return self      # a read of an earlier sync was served before the answer that brought this one
        c = replace(self, suspect=None, synced=msg.mark, left=leave(self.left, self.suspect, self.synced, msg.mark),
                    sync_sends=0, sync_stalled=None)
        if self.synced is None or msg.mark == self.synced:
            return c
        return c.synced_to()

    def restart(self):
        """Timeout or restart: a send may be out that the durable record does not show.
        A hold starts again from its read (M1r4)."""
        c = replace(self, live=None, unresolved=self.unresolved or self.frozen is not None)
        if self.held and self.phase in HOLD:
            return replace(c, phase="checking")
        return c

    def resume(self):
        """Send again what was out when it stalled: the create, the probe or the read.
        A hold starts again from its read (M1r4)."""
        return replace(self, phase="checking" if self.held else self.stage, sends=0, result=None)

    def landed(self, rid, parent):
        """One of our IDs made the node: no other create of ours can land now."""
        return replace(self, outcome=(rid, 1), given_up=(), under=parent, **({"held": False} if self.held else {}))

    def flag(self, msg):
        """An echo, or the lookup's own code, sets the flag; an answer without the
        echo where this server's route would carry one clears it. A 401, 500,
        503 or 504 carries no echo on any server, an unechoed 413 may be the
        server's own size limit, before any route, and a read takes no header:
        none of these clears it."""
        if msg.echo or msg.kind in ("found", "unknown"):
            return replace(self, keeps=True)
        if (self.phase == "creating" and msg.kind in ECHOED
                or self.phase in ("probing", "looking") and msg.kind == "404"):
            return replace(self, keeps=False)
        return self

    def applied(self, msg):
        """The one rule for applied answers (E1, E4): a 201 or a replay for any ID
        the client still records, the frozen create's by whichever copy, a
        given-up one, or the maker a review learnt, is taken at once, in every
        phase but a handoff (E5). A replay of a purged node is a dead ID (E3).
        Once one of our IDs is known to have made the node, no create for it is
        sent again."""
        if msg.kind not in ("201", "replay") or msg.uid != self.uid or self.phase == "handoff":
            return None
        own = self.frozen is not None and self.rid is not None and msg.rid == self.rid
        given = next((g for g in self.given_up if g[0] == msg.rid), None)
        if msg.kind == "replay" and msg.data[1] is None:
            # A replay of a purged node, whatever ID of ours it names: the ID is dead (E3, 0h).
            c = self.landed(*((self.rid, self.frozen.parent) if own else given[:2])) if own or given else self
            if c.frozen is None:
                c = replace(c, frozen=c.local, rid=None, refused=None)
            return replace(c, phase="handoff", detail="404", live=None, sends=0)
        # The ID a review learnt made the node stays recorded: its 201 still teaches revision 1 (G4).
        maker = self.phase == "review" and self.outcome is not None and self.outcome[0] == msg.rid
        if not (own or given or maker) or own and msg.token == self.live:
            return None  # the live answer takes the ordinary path
        if self.outcome is not None and self.outcome[1] is not None and self.base is not None:
            return self  # the maker and revision 1 are known already: no news (G4)
        rid, parent = (self.rid, self.frozen.parent) if own else given[:2] if given else (msg.rid, self.under)
        node = msg.data if msg.kind == "201" else msg.data[1]
        if self.phase == "review":
            return self.learn(rid, parent, msg)
        if own:
            return replace(self, live=None).took(msg)  # this create's own answer, as if live (E1)
        c = replace(self.landed(rid, parent), live=None)
        if msg.kind == "201":
            # The node is ours, as that create made it, and is judged as a live answer would be: a
            # parent the file does not intend hands off (G3, O1); else established, the latest save
            # pending. A 201 shows revision 1 as made, always active: only its parent can differ.
            intended = (c.frozen or c.local).parent
            if node.payload.parent != intended:
                record = c if c.frozen is not None else replace(c, frozen=c.local, rid=None, refused=None)
                return replace(record, phase="handoff", base=node, sends=0, detail=None, result=None)
            return replace(c, phase="established", base=node, frozen=None, refused=None, sends=0, detail=None,
                           result=None, tag_ack=None)
        # A replay: ours, the body not shown. Read revision 1, then the head: the read path. At rest,
        # the latest save is the record the head is judged against; no create is sent.
        if c.frozen is None:
            c = replace(c, frozen=c.local, rid=None, refused=None, sends=0)  # a new record: a new count
        return replace(c, phase="fetching")

    def learn(self, rid, parent, msg):
        """A review learns that one of our IDs made the node, and stays (E5): from
        a 201, revision 1 as made, the true base; from a replay, only the maker.
        An uncertainty review then says `settled`: its question is answered and
        nothing is decided until the re-check (H1)."""
        c = replace(self.landed(rid, parent), live=None)
        if msg.kind == "201":
            c = replace(c, base=msg.data, tag_ack=c.acknowledge(msg.data) if rid == self.rid else None)
        if c.result in (Review("identity"), Review("unresolved")):
            c = replace(c, result=Review("settled"))
        return c

    def recheck(self):
        """Leave a settled review: the ordinary reads, then the one Decide on the
        true base (H1); revision 1 first when only its maker is known, as the live
        replay path does. Who issues it, and when, is slice 0d's."""
        return replace(self, phase="checking" if self.base is not None else "fetching", result=None, sends=0)

    def took(self, msg):
        """The frozen create landed, as its own 201 or replay says, by whichever copy."""
        if msg.kind == "201":
            return self.establish(msg.data, True)  # an applied answer is true on any server (N5)
        # The same create landed earlier: the node is ours.
        r, node = msg.data
        c = self.landed(self.rid, self.frozen.parent)
        if node is None:
            return replace(c, phase="handoff", detail="404")  # purged since: the ID is dead (0h)
        if node.revision == r:
            return c.establish(replace(node, payload=replace(node.payload, body=self.frozen.body)), True)
        return replace(c, phase="fetching")

    def receive(self, msg):
        """An answer, judged from itself and the record alone."""
        if msg.token == SYNC:
            return self.synced_read(msg)
        marked = self.judge_mark(msg)
        if marked is not None:
            return marked
        taken = self.applied(msg)
        if taken is not None:
            return taken
        if msg.token != self.live or msg.uid != self.uid:
            return self
        c = replace(self, live=None).flag(msg)
        if msg.kind == "401":
            # Not applied. Authentication is slice 0f; resume sends the same request.
            return replace(c, phase="stalled", stage=c.phase, result="401")
        if c.phase == "probing":
            # unknown_request: the flag is set; a plain 404: an older server. A fault: ask again,
            # while the create keeps a request of the budget; else send it uncovered.
            return c if msg.kind in FAULTS and c.sends < ATTEMPT_BUDGET - 1 else replace(c, phase="creating")
        if c.phase != "creating":
            return c.read(msg)
        if msg.kind in ("201", "replay"):
            return c.took(msg)
        if msg.kind == "412":
            # No given-up ID is ever marked landed here: a late answer is taken at once (E4).
            if not (msg.echo and c.covered):
                # No promise: a send on a clear flag may have landed unstamped. The fallback reads.
                return replace(c, phase="checking")
            # This create did not land and never will: the echoed 412 is rule 9's evidence.
            c = replace(c, outcome=(c.rid, None))
            if any(g[3] is None for g in c.given_up):
                return replace(c, phase="looking")
            return replace(c, phase="review", result=Review("identity"))
        if msg.kind in REFUSED:
            return c.refuse(msg.kind)
        # 503: not applied; 500, 504: may have made the node. The same create again.
        return replace(c, unresolved=c.unresolved or msg.kind in UNKNOWN)

    def read(self, msg):
        """An answer to a lookup, to a read of revision 1, or to a read of the head."""
        if msg.kind in FAULTS:
            return replace(self, phase="checking") if self.held else self  # read again; a hold, from its read (M1r4)
        if self.phase == "looking":
            return self.looked(msg)
        if self.held and self.phase == "checking" and msg.kind in ("404", "read"):
            # Rule 5, after a sync: the node read again (a 404: there is none, as before the create);
            # then the lookups, every given-up ID's and this create's own.
            return replace(self, phase="looking", detail="none" if msg.kind == "404" else msg.data)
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
        # No promise: adopt only a revision 1 provably the frozen create, while a send
        # may have made it and the latest save still is it; review anything else.
        if self.unresolved and self.holds(self.frozen) and self.agrees(head):
            return self.establish(head, False)
        return replace(self, phase="review", detail=head, result=Review("identity"))

    def looked(self, msg):
        """A lookup's answer, after the echoed 412: its own code is its proof."""
        pending = [g for g in self.given_up if g[3] is None]
        if not pending and self.held and self.outcome is None:
            return self.looked_held(msg)
        if not pending:
            return self  # settled meanwhile by a late answer: nothing was asked
        gid, parent, covered, _ = pending[0]
        if msg.kind == "found":
            c = self.landed(gid, parent)
            return replace(c, phase="handoff", detail="404") if msg.data[1] is None else replace(c, phase="fetching")
        if msg.kind != "unknown":
            # A plain 404: an older server after all. Nothing is final: review.
            return replace(self, phase="review", result=Review("identity"))
        # unknown_request after the echoed 412: never, for a covered create; else not final. After a
        # sync, final only if every copy carried a mark: none went out with none (`bare`).
        covered = covered and not (self.left and self.bare)
        rest = tuple(g if g[0] != gid else g[:3] + ("unknown",) for g in self.given_up if g[0] != gid or not covered)
        if any(g[3] is None for g in rest) or self.held and self.outcome is None:
            return replace(self, given_up=rest)
        # A given-up create sent on a clear flag may have landed unstamped: its outcome is unknown.
        return replace(self, given_up=rest, phase="review", result=Review("unresolved" if rest else "identity"))

    def looked_held(self, msg):
        """The lookup's answer for the frozen create, held back after a sync
        (rule 5), asked after the node was read again. Found: it made the node,
        the backup held it. unknown_request, for a covered create: it did not
        land and never will, as every copy carried a mark. Then no node, as
        before the create: the same create again, its ID and its body, with the
        new mark. A node none of our IDs made: as after an echoed 412, a review.
        A given-up ID unknown and uncovered, or a plain 404: nothing is final."""
        if msg.kind == "found":
            c = replace(self.landed(self.rid, self.frozen.parent), held=False)
            return replace(c, phase="handoff", detail="404") if msg.data[1] is None else replace(c, phase="fetching")
        if msg.kind != "unknown" or not self.covered or self.bare:
            # Not final: a copy sent on a clear flag, or with no mark, may still land.
            return replace(self, phase="review", result=Review("unresolved"), held=False)
        if any(g[3] == "unknown" for g in self.given_up):
            return replace(self, phase="review", result=Review("unresolved"), held=False, outcome=(self.rid, None))
        if self.detail == "none":
            return replace(self, phase="creating", held=False, detail=None, unresolved=False)
        return replace(self, phase="review", result=Review("identity"), held=False, outcome=(self.rid, None))

    def acknowledge(self, node):
        f = self.frozen
        if same_raw(self.local.tags, f.tags) and f.tags is not None and f.tags != node.payload.tags:
            return (f.tags, node.payload.tags)
        return None

    def establish(self, node, known):
        """Take node as the base; known: our create made it, as a 201 or a
        replay says, rather than a head that only looks like it. The node
        exists, so no given-up create can make it now: they are dropped."""
        c = self.landed(self.rid, self.frozen.parent) if known else replace(self, given_up=())
        return replace(c, phase="established", base=node, frozen=None, sends=0, tag_ack=self.acknowledge(node),
                       detail=None)

    def refuse(self, code):
        """Retire a refused create and give its ID up, always: a copy may still be
        out, or a proxy may have sent one twice (D1). Rule 9's lookup settles it."""
        held = self.holds(self.frozen)
        c = replace(self, given_up=self.given_up + ((self.rid, self.frozen.parent, self.covered, None),))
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
    mark: int | None = 0     # the restore mark (M1r2); None: a server that shows none and checks none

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
        answer its create route makes, the body's 413 included; a fault is
        modelled without it."""
        assert msg.uid == NOTE_ID
        if fault in ("401", "503", "500") or (fault == "504" and msg.kind != "create"):
            return self, replace(msg, kind=fault, data=None, mark=None)
        if msg.kind == "sync":
            return self, replace(msg, kind="mark", mark=self.mark)   # the sync's read: the database's mark now
        gone = self.reserved or self.node is None
        shown = None if gone else replace(self.node, payload=replace(self.node.payload, body=None))
        # The restore mark (M1r2) is on every answer about the node or a request, not on a fault, nor on
        # a 400 or 413 answered before anything is read (the guide, "The restore mark", "On answers").
        mark = self.mark
        if msg.kind == "get":
            kind = "404" if gone else "read"
            return self, replace(msg, kind=kind, data=None if gone else self.node, mark=mark)
        if msg.kind == "getrev":
            first = None if gone else self.revision(1)
            return self, replace(msg, kind="rev" if first else "norev", data=first, mark=mark)
        made = [r for rid, r in self.stamps if rid == msg.rid] if self.modern else []
        if msg.kind == "lookup":
            # GET /v1/requests/{id}: the change that ID made, or its own 404: not so far.
            if not self.modern:
                return self, replace(msg, kind="404", data=None, mark=None)
            # It takes no header, so it has no echo: its own code is its proof.
            if made:
                return self, replace(msg, kind="found", data=(made[0], shown), mark=mark)
            return self, replace(msg, kind="unknown", data=None, mark=mark)
        assert msg.kind == "create"  # PUT with If-None-Match: *
        echo = self.modern
        if msg.data.tags is not None and EMOJI[0] in msg.data.tags:
            return self, replace(msg, kind="400", data=None, echo=echo, mark=None)
        if msg.data.body == HUGE:
            return self, replace(msg, kind="413", data=None, echo=echo, mark=None)  # the route's own: echoed
        if made:
            # The same create: change nothing; answer the change and the node as it is now.
            return self, replace(msg, kind="replay", data=(made[0], shown), echo=True, mark=mark)
        if mark is not None and msg.mark is not None and msg.mark != mark:
            # Judged after the request ID, before the node: a 412 restored, nothing written, echoed.
            return self, replace(msg, kind="restored", data=None, echo=True, mark=mark)
        if self.node or self.reserved:
            return self, replace(msg, kind="412", data=None, echo=echo, mark=mark)
        if msg.data.parent and not self.parent_valid:
            return self, replace(msg, kind="409", data=None, echo=echo, mark=mark)
        node = Node(replace(msg.data, tags=server_tags(msg.data.tags)))
        node = replace(node, payload=replace(node.payload, props=stored_props(msg.data.kind, msg.data.props)))
        server = replace(self, node=node, stamps=self.stamps | ({(msg.rid, 1)} if self.modern else set()))
        if fault == "504":
            return server, replace(msg, kind="504", data=None, mark=None)
        return server, replace(msg, kind="201", data=node, echo=echo, mark=mark)


@dataclass(frozen=True)
class Bounds:
    peers: int = 1          # peer actions on the server
    faults: bool = True     # 401, 503, 500 and 504 answers to any request
    refusable: bool = True  # local saves the server refuses: EMOJI (400), HUGE (413)
    edits: bool = True      # local saves at all
    restores: int = 0       # a backup, then `techo restore` from it once: a fresh mark (M1r2)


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
    abandoned: frozenset = frozenset()  # IDs whose refusal the client took: given up (D1)
    shown: frozenset = frozenset()      # IDs an answer delivered to the client showed made the node
    kinds: frozenset = frozenset()      # (token, kind) of every request sent
    intended: Payload | None = None     # the user's latest save when a late answer began a record at rest
    nevered: frozenset = frozenset()    # covered IDs whose lookup, asked after the evidence, said not so far
    never: frozenset = frozenset()      # IDs the client has concluded will never land
    spent: int = 0                 # requests since the frozen create's first send or a resume
    current: str | None = None     # the ID of the latest create sent
    doubt: frozenset = frozenset() # its tokens no "not applied" answer settled while deliverable
    live: frozenset = frozenset()  # tokens sent since the last restart: their answers are delivered
    restarted: bool = False        # a restart after that create went out
    taken: bool = False            # a delivered answer showed the ID in use: a 412, a replay, a lookup hit
    evidence: bool = False         # an echoed 412 to a create of this node was delivered
    asked: frozenset = frozenset() # lookup tokens of our IDs sent once that evidence was known
    flagged: bool = True           # an echo, or a lookup's own code, seen (as the seeds' earlier write), none denied since
    uncovered: frozenset = frozenset()  # IDs with a create sent while there was no such evidence
    upgraded: bool = False         # the old server was upgraded once: same data, no IDs on earlier changes
    previous: Client | None = None # the client before its last request went out: a crash can return to it
    issued: int = 0                # the highest token sent: tokens are never reused, across crashes too
    then: tuple = (False, False, frozenset(), frozenset(), frozenset())  # taken, evidence, abandoned, shown,
    #                                                                        nevered with that client: a crash rolls them back
    dead: bool = False             # a delivered answer showed the node gone
    # The restore mark (M1r2): a backup of the server, once; whether the server was restored from it, a
    # fresh mark taken. After a restore the checks are restore_check's.
    backup: Server | None = None
    restored: bool = False
    strips: str | None = None      # a proxy strips Techo-Mark: from the sync's read ("sync"), or from all ("all")
    again: bool = False            # M1r4: restored a second time, from the same backup, during a hold

    @property
    def unsure(self):
        """Whether a send of the current create may have made the node, as far
        as the client can know: one is unsettled, or a restart lost what it knew."""
        return self.restarted or bool(self.doubt)


# Capture at the top level or under a Project; the last omits the tags property.
CAPTURES = (("capture", None, ()), ("capture child", PROJECT_ID, ()), ("capture untagged", None, None))
EDITABLE = ("queued", "stalled", "refused", "merging", "review") + LIVE
TAGS = {"tags home": ("Work Space",), "tags office": ("office",), "tags future": ("Server Future",),
        "tags omit": None, "tags emoji": EMOJI}
TITLES = ("Studio", "Mine")
SERVES = (("serve", None), ("busy", "503"), ("crash", "500"), ("late", "504"), ("denied", "401"))
NOT_APPLIED = ("412", "400", "409", "413", "503", "401")  # answers that settle a create sent
REQUESTS = ("create", "get", "getrev", "lookup", "sync")  # "sync": the sync's own read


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
    (docs/api.md:288): a peer purging an active node trashes it first, two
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
    ours = msg is not None and msg.kind == "lookup" and msg.rid in {rid for rid, _ in requests}
    asked = w.asked | ({msg.token} if ours and w.evidence else set())
    uncovered, previous = w.uncovered, None
    if client.frozen is not None and client.frozen != w.client.frozen:
        spent = 0
    if msg is not None:
        spent += 1
        live |= {msg.token}
        # A probe or a lookup names the create it is for in its data; a create in its ID.
        rid = msg.rid if msg.kind == "create" else msg.data if msg.kind == "lookup" else None
        if rid is not None and rid != current:
            current, doubt, restarted = rid, frozenset(), False
        if msg.kind == "create":
            doubt |= {msg.token}
            requests |= {(msg.rid, msg.data)}
            if not w.flagged:
                uncovered |= {msg.rid}
        if w.client.frozen is not None and client.rid == w.client.rid:
            # Never past a freeze: the create record, its covered mark included, is written
            # before its first send.
            previous = replace(w.client, covered=client.covered)
            w = replace(w, then=(w.taken, w.evidence, w.abandoned, w.shown, w.nevered))
    kinds = w.kinds | ({(msg.token, msg.kind)} if msg else set())
    return replace(w, client=client, wire=wire + ((msg,) if msg else ()), spent=spent, doubt=doubt, live=live, kinds=kinds,
                   current=current, restarted=restarted, requests=requests, asked=asked, uncovered=uncovered,
                   previous=previous, issued=max(w.issued, msg.token if msg else 0))


def edit(c, **changes):
    return replace(c, local=replace(c.local, **changes)).after_save()


def beliefs(w, c, d):
    """The IDs the client has just concluded will never land: a final 412 or
    refusal, and the given-up IDs it drops once the node's maker is known. The
    fallback's adopt drops them with the maker unknown: no belief at all."""
    if d.phase == "established" and d.outcome is None:
        return set()
    gone = {g[0] for g in c.given_up} - {g[0] for g in d.given_up}
    if d.outcome != c.outcome and d.outcome is not None:
        gone |= {d.outcome[0]} if d.outcome[1] is None else set()
        gone -= {d.outcome[0]} if d.outcome[1] is not None else set()
    return gone


def enabled(w, bounds=FULL):
    c = w.client
    if c.phase == "empty":
        for label, parent, tags in CAPTURES:
            # The flag is the client's, per server: a capture keeps it.
            yield label, replace(w, client=replace(c, phase="queued", uid=NOTE_ID,
                                                     local=Payload(parent=parent, tags=tags)))
    elif c.phase in EDITABLE and bounds.edits:
        for body in ("A", "B") + ((HUGE,) if bounds.refusable else ()):
            if body != c.local.body:
                yield "save " + body, replace(w, client=edit(c, body=body), previous=None)
        for title in TITLES:
            if title != c.local.title:
                yield "title " + title, replace(w, client=edit(c, title=title), previous=None)
        for label, tags in TAGS.items():
            if c.local.tags != tags and (bounds.refusable or tags != EMOJI):
                yield label, replace(w, client=edit(c, tags=tags), previous=None)
        # The user changes the Note's intended parent: a sent field, so a new create.
        parent = None if c.local.parent else PROJECT_ID
        yield ("parent none" if parent is None else "parent project",
               replace(w, client=edit(c, parent=parent), previous=None))
    yield "disconnect" if w.online else "connect", replace(w, online=not w.online)
    if c.local and c.local.parent and not w.parent_known:
        yield "parent ready", replace(w, parent_known=True)
    if c.live is not None:
        # Drop volatile callback ownership. Already queued requests may still commit.
        yield "restart/timeout", replace(w, client=c.restart(), live=frozenset(),
                                         restarted=w.restarted or w.current is not None, previous=None)
    if w.previous is not None:
        # A crash that lost the client's last transition after its request went out:
        # restart from the state before it. The dead ghost goes with the lost answer.
        restored = replace(w.previous, serial=max(w.previous.serial, w.issued)).restart()
        yield "crash", replace(w, client=restored, live=frozenset(), previous=None, dead=False, taken=w.then[0],
                               evidence=w.then[1], abandoned=w.then[2], shown=w.then[3], nevered=w.then[4],
                               restarted=w.restarted or w.current is not None, spent=0)
    if bounds.restores and w.backup is None and w.server.mark is not None:
        yield "backup", replace(w, backup=w.server)    # `techo backup`: the data, IDs included
    if bounds.restores and w.backup is not None and not w.restored:
        # `techo restore` from it: the backup's data, under a mark it never had.
        back = replace(w.backup, mark=w.server.mark + 1, modern=w.server.modern)
        yield "restore", replace(w, server=back, restored=True, maker=None if w.backup.node is None else w.maker)
    if bounds.restores > 1 and w.restored and not w.again and c.held:
        # M1r4: `techo restore` again, from the same backup, while the create is held from the first: a mark
        # of its own. The hold meets it as any answer showing another mark: a sync, then the hold again.
        back = replace(w.backup, mark=w.server.mark + 1, modern=w.server.modern)
        yield "restore again", replace(w, server=back, again=True, maker=None if w.backup.node is None else w.maker)
    if not w.server.modern and not w.upgraded:
        # The server is upgraded to slice 10, once: no downgrade (an older build refuses a migrated database).
        yield "upgrade", replace(w, server=replace(w.server, modern=True), upgraded=True)
    if w.server.modern and not c.keeps:
        # The flag is the server's: another Note's write is answered with the echo. (Its mark is that
        # Note's to judge; this one meets marks on its own answers.)
        yield "elsewhere", replace(w, client=replace(c, keeps=True, fresh=False), flagged=True, previous=None)
    if c.phase == "stalled":
        yield "resume", replace(w, client=c.resume(), spent=0, previous=None)
    if c.phase == "refused":
        yield "retry", replace(w, client=replace(c, phase="queued", refused=None), previous=None)
    if c.phase == "merging":
        yield "apply", replace(w, client=c.apply(), previous=None)
    if c.phase == "review" and c.result == Review("settled"):
        # The re-check: the user's, or slice 0d's, command to leave a settled review (H1).
        yield "recheck", replace(w, client=c.recheck(), spent=0, previous=None)
    if w.online and c.suspect is not None and not c.sync_stalled and len(w.wire) < WIRE:
        # The sync's own read, due while an answer's mark is unjudged; sent again on its timer, one still out
        # or not (a read can answer after its resend, or after the stall), until one shows a mark, within its
        # budget: then the sync stalls, for the person to see and resume (S2-C; round 4).
        if c.sync_sends >= SYNC_BUDGET:
            yield "sync", replace(w, client=replace(c, sync_stalled="unanswered"))
        else:
            yield "sync", replace(w, client=replace(c, sync_sends=c.sync_sends + 1),
                                  wire=w.wire + (Message("sync", SYNC, NOTE_ID, c.sync_round),))
    if c.sync_stalled:
        yield "resume sync", replace(w, client=replace(c, sync_stalled=None, sync_sends=0))
    eligible = c.phase in LIVE or (c.phase == "queued" and (c.local.parent is None or w.parent_known))
    if w.online and eligible and c.live is None and len(w.wire) < WIRE:
        if c.suspect is not None:
            # While a sync is due the Note sends nothing but the sync's read (round 4): the dispatch waits, a
            # step that changes nothing; after the sync decides it goes on by itself.
            yield "dispatch waits", w
        else:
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
                if w.strips == "all" or w.strips == "sync" and msg.kind == "sync":
                    reply = replace(reply, mark=None)   # a proxy strips the mark (not covered: S2-C, S3-3)
                made = msg.kind == "create" and server.node != w.server.node
                yield f"{verb} {msg.token}", replace(w, server=server, wire=rest + (reply,),
                                                     maker=msg.rid if made else w.maker)
        elif w.online and (msg.token == SYNC or unjudged(c, msg)):
            # The sync's own read, or an answer whose mark the client does not take: the ghosts learn nothing.
            yield f"deliver {msg.token}", replace(w, client=c.receive(msg), wire=rest)
        elif w.online:
            deliverable = msg.token in w.live
            settled = {msg.token} if deliverable and msg.kind in NOT_APPLIED else set()
            d = c.receive(msg)
            acted = msg.token == c.live and msg.uid == c.uid
            shows = msg.kind in ("412", "replay", "found")
            # A create's answers name its ID; a lookup's, the ID asked; a read's, none.
            proof = deliverable and (msg.echo or msg.kind in ("found", "unknown"))
            denial = deliverable and (msg.kind in ECHOED and not msg.echo
                                      or msg.kind == "404" and msg.rid is not None)
            gone = (msg.kind in ("404", "norev") and msg.rid is None
                    or msg.kind in ("replay", "found") and msg.data[1] is None)
            yield f"deliver {msg.token}", replace(
                # A late applied answer for an ID of ours also shows the ID in use (E4). A record
                # begun at rest by a late answer starts a new count of requests. One that changes the
                # frozen create or its ID is written durably: a crash cannot undo it (round 4).
                w, client=d, wire=rest, doubt=w.doubt - settled,
                previous=w.previous if (d.frozen, d.rid) == (c.frozen, c.rid) else None,
                spent=0 if c.frozen is None and d.frozen is not None else w.spent,
                # The save the user had when a late answer began a record at rest: what it intends.
                intended=c.local if c.frozen is None and d.frozen is not None else w.intended,
                taken=w.taken or (deliverable and shows)
                or (msg.kind in ("201", "replay") and msg.rid in w.abandoned | {w.current}),
                evidence=w.evidence or (deliverable and msg.kind == "412" and msg.echo),
                flagged=(w.flagged or proof) and not denial,
                # The purge is shown by an answer the client took, or a replay of a purged node (E3).
                dead=w.dead or (acted and gone)
                or (msg.kind == "replay" and msg.data[1] is None and msg.rid in dict(w.requests)),
                never=w.never | beliefs(w, c, d),
                shown=w.shown | ({msg.rid} if msg.kind in ("201", "replay", "found") else set()),
                nevered=w.nevered | ({msg.rid} if msg.kind == "unknown" and msg.token in w.asked
                                     and msg.rid not in w.uncovered else set()),
                abandoned=w.abandoned | ({msg.rid} if acted and msg.kind in REFUSED and c.phase == "creating" else set()))


def leave(left, shown, synced, mark):
    """The marks left once the sync's read showed MARK: the one the answer that
    brought the sync SHOWED and the one SYNCED to before, unless either is
    MARK, the database's now. One rule for the first mark, the same mark and
    a restore (restore-mark.md, `write-marks-left`)."""
    return frozenset((left | {shown, synced}) - {mark, None, UNSHOWN})


def unjudged(c, msg):
    """Whether the client sets MSG aside for its mark alone: any answer while a sync is due; one synced away
    from, or another than (or a first before) the one synced to; a 412 restored with no mark shown. From the
    client's record and the answer, as the client judges it."""
    if msg.uid != c.uid:
        return False
    if c.suspect is not None:
        return True
    if msg.mark is None:
        return msg.kind == "restored"
    return msg.mark in c.left or msg.mark != c.synced


def own(d):
    """Whether a decision takes the node as the client's own."""
    return not (d.phase == "review" and d.result == Review("identity"))


def dead(d):
    return d.phase == "handoff" and d.detail == "404"


def server_kind(w):
    return "with the ID" if w.server.modern else "without it"


DECISIONS = Counter()  # (server kind, decision)
REVIEWS = Counter()    # (server kind, reason)


def oracle_ack(w, tags):
    """The acknowledgment ground truth gives for these raw tags: the server's
    own folding of them, once it stored them for a create of ours."""
    sent = dict(w.requests)
    if tags is not None and w.maker and same_raw(sent[w.maker].tags, tags):
        return (tags, server_tags(tags))
    return None


def check_decision(w, v, msg):
    """Precision: a recovery ends where the server's history says it should.
    The oracle's inputs are ground truth: revision 1 as stored, the create as
    sent (the wire's record), the head from the answer, the acknowledgment
    from what the server stored. Where a client field picks the path
    (outcome), the check is OF that choice, held to the ghosts."""
    c, d = w.client, v.client
    kind = server_kind(v)
    truth = v.server.stored(1) if v.maker else None
    # The create as sent, by its ID; for a record begun at rest by a late answer (no create of
    # its own, E4), the save the user had then, from the ghosts, never the client's record.
    f = v.intended if c.rid is None else dict(v.requests).get(v.current)
    if d.phase in ("refused", "queued"):
        return
    if d.phase in LIVE + ("stalled",):
        if d.phase == "fetching":
            assert v.maker == d.outcome[0], "create: fetch revision 1 only once one of our IDs made it"
        if c.phase == "fetching" and d.phase == "checking":
            assert d.base == truth, "create: revision 1 as our create made it is the true base"
        return
    # Rule 9, from the ghosts: before a decision every given-up ID is settled, the maker shown
    # to the client, or each shown never. Only an uncertain decision may leave one unsettled:
    # the fallback (the client's chosen path, held to the ghosts below), or a review of an
    # uncovered ID's not-so-far.
    fallback = c.outcome is None and msg.kind in ("read", "404")
    pending = set() if v.maker is not None and v.maker in v.shown else v.abandoned - v.nevered
    assert fallback or not pending or d.phase == "review" and pending <= v.uncovered, \
        "Rule 9: every given-up ID is settled before a decision"
    if msg.kind in ("404", "norev"):
        assert dead(d), "create: a 404 to a read of the node hands off a dead ID"
    # The decision is uncertain only through an ID of its own sent on a clear flag: this create,
    # or one it gave up and could not settle.
    unsure = v.current in v.uncovered or d.phase == "review" and d.result == Review("unresolved")
    if v.server.modern and not dead(d) and not unsure:
        # S4: after a final answer, the node is taken as ours exactly when one of our IDs made it.
        assert own(d) == (v.maker is not None), "S4: mine is mine"
    if dead(d):
        DECISIONS[kind, "dead"] += 1
        assert v.server.reserved and w.taken | (msg.kind in ("412", "replay", "found")), \
            "create: an ID is dead only once it was shown in use and is gone"
        return
    if d.phase == "review" and d.result == Review("unresolved"):
        # An earlier create's outcome is unknown: it went out on a clear flag, and not so far proves nothing.
        # An earlier create's outcome is unknown (C): only an uncovered create's not-so-far leaves it
        # so. From the ghosts: a create given up and sent on a clear flag that made no node, or that
        # made it unstamped.
        unknown = v.abandoned & v.uncovered
        REVIEWS[kind, "an earlier create unknown" if unknown
                else "unresolved" if v.maker is None else "unresolved, needless"] += 1
        assert unknown, "create: review as unresolved only when a create given up went out on a clear flag"
        return
    if d.phase == "review" and d.result == Review("identity"):
        REVIEWS[kind, "identity" if v.maker is None else "identity, needless"] += 1
        assert v.maker is None or not v.server.modern or v.current in v.uncovered, \
            "create: identity review only for a node that is not ours, or when this create went out on a clear flag"
        return
    head = msg.data if msg.kind in ("read", "201") else v.server.node
    if c.outcome is None and msg.kind == "read":
        # The fallback, which may only adopt revision 1 exactly as the create stores it; holds
        # compares the file, the user's latest save, with the create sent.
        stored = replace(f, tags=server_tags(f.tags), props=stored_props(f.kind, f.props))
        assert (d.phase == "established" and d.base == head == Node(stored) and c.holds(f) and w.unsure), \
            "create: without the echo, adopt only revision 1 exactly as the create stores, while a send may have made it"
        DECISIONS[kind, "adopt" if v.maker else "adopt, not ours"] += 1
        return
    if d.phase == "established" and msg.kind in ("201", "replay"):
        DECISIONS[kind, "created" if msg.kind == "201" else "replayed"] += 1
        assert d.base == truth, "create: revision 1 as our create made it is the base"
        return
    ack = oracle_ack(v, c.local.tags)
    outcome = merge(doc(truth.payload), doc(c.local), doc(head.payload), ack)
    kept = Doc(c.local.body, effective_tags(c.local.tags, head.payload.tags, ack), c.local.title)
    if d.phase == "handoff":
        DECISIONS[kind, "handoff"] += 1
        assert (head.state, head.payload.parent) != ("active", f.parent) and d.base == truth, \
            "create: hand off a lifecycle or parent change with the true base"
        return
    assert (head.state, head.payload.parent) == ("active", f.parent), \
        "create: adopt or merge only an active node under the intended parent"
    meta = ((head.payload.kind, head.payload.content_type) == (f.kind, f.content_type)
            and head.payload.props == stored_props(f.kind, f.props))
    if d.phase == "established":
        DECISIONS[kind, "rebase"] += 1
        got = Doc(d.local.body, effective_tags(d.local.tags, d.base.payload.tags, oracle_ack(v, d.local.tags)),
                  d.local.title)
        assert d.base == head and got == outcome, f"create: kept the local save where the history merges to {outcome}"
    elif d.phase == "merging":
        DECISIONS[kind, "merging"] += 1
        assert d.result == outcome != kept and d.base == truth and d.detail == head, \
            f"create: merged to {d.result} where the history merges to {outcome}"
    else:
        assert d.phase == "review", "create: a decision ends a recovery"
        if d.result == Review("fields"):
            REVIEWS[kind, "fields"] += 1
            assert not meta and d.base == truth, "create: a changed field no merge covers, on the true base"
        elif d.result == Review("normalization") and not isinstance(outcome, Review):
            # The client does not know the folding the server stored: a needless review, never a loss.
            REVIEWS[kind, "normalization, needless"] += 1
            assert d.base == truth, "create: a review carries the true base"
        else:
            REVIEWS[kind, d.result.reason] += 1
            assert d.result == outcome and d.base == truth, f"create: review where the history merges to {outcome}"


RESTORES = Counter()   # what the restore paths reached (M1r2)


def called_landed(c, d):
    """The IDs the client has just called landed: an outcome learnt, or a given-up ID marked landed."""
    out = set()
    if d.outcome != c.outcome and d.outcome and d.outcome[1] is not None:
        out.add(d.outcome[0])
    return out | ({g[0] for g in d.given_up if g[3] == 1} - {g[0] for g in c.given_up if g[3] == 1})


def restore_check(w, event, v):
    """The checks once the server was restored (M1r2, restore-mark.md), on every
    transition: the one lineage's checks no longer hold; these do."""
    c, d = w.client, v.client
    if c.uid:
        assert d.uid == c.uid == NOTE_ID, "create: the ID never changes"
    msg = None
    if event.startswith("deliver "):
        msg = next(m for m in w.wire if m.token == int(event.split()[1]) and m.kind not in REQUESTS)
    # Rule 4: an answer made by the database a restore replaced settles nothing.
    if msg is not None and msg.mark is not None and msg.mark in c.left:
        assert d == c, "restore: an answer from the database the restore replaced settled something"
        RESTORES["an answer of the old database dropped"] += 1
    # Rule 3: while a sync is due the client does not know which database is serving: no answer but the
    # sync's own read settles anything, whatever mark it shows.
    if msg is not None and msg.token != SYNC and c.suspect is not None:
        assert d == c, "restore: an answer settled something while a sync was due"
    # S1-A (the M1r2 review, round 3): once the client has a sign of the restore (a sync due, or the mark of
    # the database now serving synced to), no create is called landed unless that database holds it.
    if (c.suspect is not None or c.synced == v.server.mark) and event != "crash":
        for rid in called_landed(c, d):
            assert (rid, 1) in v.server.stamps, \
                "S1-A: after a sign of the restore, a create called landed the database now serving does not hold"
    for m in v.wire:
        if m not in w.wire and m.kind == "restored":
            # R2: a copy of a create that landed in the database now serving is replayed, never refused.
            assert not any(rid == m.rid for rid, _ in v.server.stamps), "R2: a landed create's copy refused restored"
    made = [rid for rid, _ in v.server.stamps]
    assert len(made) == len(set(made)) <= 1, "S1: the node is made once in the database now serving"
    if d.outcome != c.outcome and d.outcome is not None and msg is not None and msg.mark == v.server.mark:
        rid, r = d.outcome
        if r is not None:
            assert (rid, 1) in v.server.stamps, "S2m: a landed belief, shown by the database now serving, is true of it"
        else:
            assert rid not in made and not any(
                m.kind == "create" and m.rid == rid and (m.mark is None or m.mark == v.server.mark)
                for m in v.wire), "S2m: a create believed never to land can land in the database now serving"
    sent = [m for m in v.wire if m not in w.wire and m.kind == "create"]
    if c.held:
        assert not sent, "rule 5: a create held back after a sync is sent again only once settled"
    if c.held and not d.held and event != "crash":
        # Released to go again only by its own lookup's unknown_request, under the new mark.
        if d.phase == "creating":
            assert msg is not None and msg.kind == "unknown" and msg.rid == c.rid and msg.mark == d.synced, \
                "rule 5: a held create goes again only once its lookup said unknown_request"
            RESTORES["sent again as it was"] += 1
        else:
            RESTORES["found: the backup held it" if d.outcome and d.outcome[1] else "settled otherwise"] += 1
    if d.synced != c.synced and d.outcome != c.outcome and d.outcome and d.outcome[1] is not None:
        RESTORES["a replay showing the new mark: it landed, the backup held it"] += 1


def quiet_while_due(w, event, v):
    """While a sync is due the Note sends nothing but the sync's read (round 4). The step whose read decides
    the sync sends what the decision asks."""
    if w.client.suspect is not None and v.client.suspect is not None:
        sent = [m for m in v.wire if m not in w.wire and m.kind in REQUESTS and m.token != SYNC]
        assert not sent, f"create: {event} sent {sent[0].kind} while a sync was due"


def check(w, event, v):
    quiet_while_due(w, event, v)
    if w.restored or v.restored:
        return restore_check(w, event, v)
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
    elif event.startswith("parent "):
        parent = None if event == "parent none" else PROJECT_ID
        assert d.local == replace(c.local, parent=parent), "create: a change of the intended parent is recorded"
    elif event == "apply":
        # The oracle's merge, from revision 1 as our create made it, the record's head and the latest save.
        merged = merge(doc(v.server.stored(1).payload), doc(c.local), doc(c.detail.payload),
                       oracle_ack(v, c.local.tags))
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
    new = [m for m in v.wire if m not in w.wire and m.kind in REQUESTS and m.token != SYNC]
    for msg in new:
        assert msg.uid == c.uid and msg.token > c.serial, "create: each request gets a fresh token"
        if msg.kind == "create":
            assert msg.data == (c.frozen or c.local), "create: a resend is the frozen create"
            assert not msg.data.parent or w.parent_known, "create: a child waits for its parent"
            assert msg.rid not in w.abandoned, "create: a given-up ID is never sent again"
            assert not w.taken, "create: once the ID is shown in use, nothing creates it again"
        elif msg.rid is None or msg.rid in {rid for rid, _ in w.requests}:  # a probe asks about a fresh ID
            assert w.taken, "create: read or ask only once the ID was shown in use"
        else:
            assert c.fresh or event == "crash", "create: a probe only on a fresh flag, before the first create"
        if msg.kind == "lookup" and msg.rid in {rid for rid, _ in w.requests}:
            assert msg.rid in w.abandoned, "create: ask only about a given-up ID"
            assert w.evidence, "N1: a lookup is asked only once an echoed 412 showed the ID in use"
    if w.dead:
        # A lookup asks about a request ID, not the node: rule 9 still settles given-up IDs.
        assert all(m.kind == "lookup" for m in new), "create: no request is sent to a dead ID"
    sent = [rid for rid, _ in v.requests]
    assert len(sent) == len(set(sent)), "create: an ID is never sent with two different creates"
    if event == "resume":
        assert d.sends == 0, "create: a resume resets the count"
    assert v.spent <= ATTEMPT_BUDGET, "create: the budget bounds requests between resumes"
    # Only while the maker is unknown: once one of our IDs made the node, no create of ours can.
    if d.frozen and d.phase in ("checking", "fetching", "looking", "stalled") and not (d.outcome and d.outcome[1]):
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
    aside = msg is not None and (msg.token == SYNC or unjudged(c, msg))  # the sync's read, or set aside
    acted = msg is not None and not aside and msg.token == c.live
    # A late applied answer or replay for a given-up ID settles it (N5), whatever token it answers.
    # An applied answer for an ID the client records, by any copy, is taken (E1, E4).
    recorded = ({g[0] for g in c.given_up} | ({c.rid} if c.frozen is not None and c.rid else set())
                | ({c.outcome[0]} if c.phase == "review" and c.outcome is not None else set()))
    late = (msg is not None and not aside and not acted and msg.kind in ("201", "replay") and msg.uid == c.uid
            and c.phase != "handoff" and (msg.rid in recorded or msg.kind == "replay" and msg.data[1] is None))
    if msg and not acted and not late:
        # Its mark is read all the same (M1r2): a sync falls due, or its read settles which mark is synced to.
        assert replace(c, synced=d.synced, left=d.left, suspect=d.suspect, sync_sends=d.sync_sends,
                       sync_stalled=d.sync_stalled, sync_round=d.sync_round) == d, \
            "create: a retired token's answer changes nothing"
    if late and d.phase == "handoff" and msg.kind == "201":
        # A late 201 judged as a live answer: a state or parent the file does not intend (G3).
        # The create as sent, or, frozen and unsent, as frozen; at rest, the user's save.
        intent = dict(w.requests).get(c.rid) if c.frozen is not None and c.rid else None
        intent = intent or (c.frozen if c.frozen is not None else c.local)
        assert d.base == v.server.stored(1) and (d.base.state, d.base.payload.parent) != \
            ("active", intent.parent), "create: a late 201 hands off only a state or parent change"
    if late and c.phase == "review" and not (msg.kind == "replay" and msg.data[1] is None):
        assert d.phase == "review", "create: a review learns from a late answer and stays (E5)"
        REVIEWS[server_kind(v), f"learnt, {d.result.reason}"] += 1
        # H1: an uncertain review says settled; a real conflict, reached only by Decide, keeps its reason.
        unsure = c.result in (Review("identity"), Review("unresolved"), Review("settled"))
        assert d.result == (Review("settled") if unsure else c.result), \
            "create: a review learning a late answer says settled, deciding nothing (H1)"
        if msg.kind == "201":
            assert d.base == v.server.stored(1), "create: a review learns revision 1 from a late 201, in any order"
    # H1, from the ghosts: no identity or unresolved review once the client was shown that one of our
    # IDs made the node: the review has learnt it and says settled.
    if d.phase == "review" and d.result in (Review("identity"), Review("unresolved")):
        assert not (v.maker is not None and v.maker in v.shown), \
            "create: no uncertain review while the client was shown that one of our IDs made the node"
    # H1: a settled review decides nothing; what it learnt is ground truth: the maker, the parent it
    # sent, and, once known, revision 1 as that create made it.
    if d.phase == "review" and d.result == Review("settled"):
        assert d.outcome == (v.maker, 1) and d.under == dict(v.requests)[v.maker].parent, \
            "create: a settled review records the create of ours that made the node"
        assert d.base in (None, v.server.stored(1)), "create: a settled review's base is revision 1 as made"
    if late and d.phase == "established":
        assert d.base == v.server.stored(1) and v.maker == msg.rid, "create: a late 201 is our node, as it was made"
    if acted and msg.kind == "401":
        assert (d.phase, d.result, d.frozen) == ("stalled", "401", c.frozen), "create: a 401 stalls, frozen"
    if acted and msg.kind in FAULTS and c.phase == "probing":
        # The probe is asked again while the create keeps a request of the budget; else it goes, uncovered.
        assert (d.phase, d.frozen) == ("probing" if c.sends < ATTEMPT_BUDGET - 1 else "creating", c.frozen), \
            "create: a faulted probe is asked again within the budget"
    elif acted and msg.kind in FAULTS and c.phase != "creating":
        assert (d.phase, d.frozen) == (c.phase, c.frozen), "create: a faulted read is read again"
    if d.error is not None and d.error != c.error and event != "crash":
        # Only a 400, 409 or 413 refuses a create; a 503, 500 or 504 sends it again.
        assert acted and msg.kind == d.error in ("400", "409", "413"), "create: a refusal is recorded only from its answer"
    if acted and msg.kind in REFUSED and c.phase == "creating":
        assert d.error == msg.kind and not d.frozen, "create: a refusal is recorded and retires the create"
        # A copy may still land, or a proxy's duplicate: given up, always (D1), so its fate can be asked.
        assert c.rid in {g[0] for g in d.given_up}, "create: a refused create is given up"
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
    if acted and msg.kind in ("found", "unknown") and c.phase == "looking":
        assert msg.token in w.asked, "N1: a lookup answer is used only if it was asked after the evidence"
    if d.outcome != c.outcome and d.outcome is not None and d.outcome[1] is None:
        assert c.covered, "create: a final belief is held only for a covered create"
    if d.frozen is not None and d.covered:
        assert d.rid not in v.uncovered, "create: the covered mark is honest: every send went out on a set flag"
    if d.tag_ack is not None:
        assert server_tags(d.tag_ack[0]) == d.tag_ack[1], "create: an acknowledgment is the server's own folding"
    if event.startswith("deliver") and (d.outcome != c.outcome and d.outcome is not None or beliefs(w, c, d)):
        if beliefs(w, c, d):
            # The echo, or the lookup's own code; an applied answer or replay is true on any server.
            assert msg.echo or msg.kind in ("found", "unknown", "201", "replay"), \
                "S5: a refusal, a 412 or a not-so-far is final only with the echo, or the lookup's own code"
        # A drop as landed names the maker; a drop as never needs the node shown to exist.
        landed = d.outcome is not None and d.outcome[1] is not None
        if {g[0] for g in c.given_up} - {g[0] for g in d.given_up} and not landed:
            assert w.taken or msg.kind in ("201", "replay", "found"), \
                "Rule 9: a given-up ID is settled as never only once the node was shown to exist"
        if d.outcome != c.outcome and d.outcome[1] is not None:
            assert v.maker == d.outcome[0], "S2: a final belief is true"
    assert v.maker is None or v.maker not in v.never, "S2: an ID believed never to land never does"
    if (d.phase == "review" and c.phase != "review" and v.server.modern
            and v.current not in v.uncovered and not v.abandoned & v.uncovered):
        assert d.result.reason in MERGE_REVIEWS + ("identity", "fields"), \
            "create: with the echo, a review is only a merge conflict, a changed field, or not ours"
    if acted and c.phase in LIVE and msg.kind not in ("401",) + FAULTS:
        check_decision(w, v, msg)
    if d.phase == "established":
        assert d.base is not None, "create: established has a base"
    if d.base is not None and c.base is not None and event != "crash":
        assert d.base.revision >= c.base.revision, "create: the base never moves back"
    # E1: never refused for a create whose applied answer the client was shown.
    if d.phase == "refused":
        assert d.rid not in v.shown, "create: a refused create was not applied, as far as the client was told"
    if d.phase not in LIVE + ("stalled",):
        assert d.live is None, "create: no request is live outside the open phases"
    elif d.live is not None:
        own = {"creating": "create", **READS}.get(d.phase)
        assert (d.live, own) in v.kinds, "create: the live request is the phase's own"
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
         "500": (500, "internal"), "504": (504, "timeout"), "201": (201, None), "restored": (412, "restored")}


def answer(msg):
    """An answer as the wire carries it: status, code, replayed, echo, the item's revision."""
    status, code = CODES.get(msg.kind, (200, None))
    revision = (msg.data[0] if msg.kind in ("replay", "found")
                else msg.data.revision if msg.kind in ("201", "read", "rev") else None)
    node = msg.data[1] if msg.kind in ("replay", "found") else None
    return {"status": status, "code": code, "replayed": msg.kind == "replay", "echo": msg.echo,
            "revision": revision, "node_revision": node.revision if node is not None else None,
            "mark": msg.mark}


def step(w, event, bounds=FULL):
    for label, v in enabled(w, bounds):
        if label == event:
            check(w, event, v)
            return v
    raise AssertionError(f"Unavailable {event} in {w}")


def trace(*events, server=Server(), client=None, bounds=FULL):
    # A client never sees an echo from an old server: its flag starts clear there.
    client = client or Client(keeps=server.modern)
    w = World(server=server, client=client, flagged=client.keeps)
    for event in events:
        w = step(w, event, bounds)
    return w


def upload_handoff(c, upload=None):
    """Carry the observed canonical base, raw local tags and acknowledgment.
    UPLOAD: the upload model's namespace to build them in, so a spec's own
    steps from the hand-off are that model's; by default a fresh one."""
    upload = upload or run_path(str(Path(__file__).with_name("check-note-upload.py")))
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

    # A given-up create made the node: the refused child's copy lands once the server is upgraded, and the
    # next create, saved meanwhile with tags, finds it by the lookup after its echoed 412. Revision 1 is that
    # copy's, so it acknowledges none of the frozen create's tags; the head then rebases the save onto it.
    w = trace(*REFUSED_CHILD, "tags future", "upgrade", "folder made", "serve 1", "drop 1", "elsewhere",
              "dispatch", "serve 3", "deliver 3", "dispatch", "serve 4", "deliver 4", "dispatch", "serve 5",
              "deliver 5", server=Server(modern=False, parent_valid=False))
    assert (w.client.phase, w.client.rid, w.client.outcome, w.client.tag_ack) == ("checking", "c2", ("c1", 1), None)
    for event in ("dispatch", "serve 6", "deliver 6"):
        w = step(w, event)
    assert (w.client.phase, w.client.base, w.client.tag_ack) == ("established", w.server.node, None)

    # M1d2, the shell's own cases once a create being sent counts the model's budget. A fresh client's probe
    # is refused three times, so the create goes as the fourth request, uncovered, and its answer is lost:
    # the restart finds the budget spent, the next dispatch stalls, and a resume sends the same create again.
    fresh = dict(client=Client(keeps=False, fresh=True))
    w = trace(*start, "busy 1", "deliver 1", "dispatch", "busy 2", "deliver 2", "dispatch", "busy 3",
              "deliver 3", "dispatch", "drop 4", "restart/timeout", **fresh)
    assert (w.client.phase, w.client.sends, w.client.covered) == ("creating", ATTEMPT_BUDGET, False)
    w = step(w, "dispatch")
    assert (w.client.phase, w.client.stage, w.client.result, w.wire) == ("stalled", "creating", "budget", ())
    w = step(step(w, "resume"), "dispatch")
    assert ([(m.kind, m.rid) for m in w.wire], w.client.sends) == ([("create", "c1")], 1)

    # Three probes lost, and an old server answers the fourth with a plain 404: the budget went on the
    # probes, so the create stalls before it is sent at all, and a resume sends it. The client's first
    # Note, so it holds no mark yet, and an old server shows none.
    w = trace(*start, "drop 1", "restart/timeout", "dispatch", "drop 2", "restart/timeout", "dispatch",
              "drop 3", "restart/timeout", "dispatch", "serve 4", "deliver 4", server=Server(modern=False),
              client=Client(keeps=False, fresh=True, synced=None))
    assert (w.client.phase, w.client.sends, w.server.node) == ("creating", ATTEMPT_BUDGET, None)
    w = step(w, "dispatch")
    assert (w.client.phase, w.client.stage, w.client.result, w.wire) == ("stalled", "creating", "budget", ())
    w = step(step(w, "resume"), "dispatch")
    assert ([(m.kind, m.rid) for m in w.wire], w.client.sends) == ([("create", "c1")], 1)

    # M1d3b2, the four combinations the shell met where no row took its own event, so the Note waited
    # (one-note.md, "Waiting"): no exploration went this deep. No mark held, three probes lost, then a server
    # that shows no mark answers the fourth unknown_request: the flag is set, still fresh, and the budget went
    # on the probes, so the create stalls before it is sent; a resume sends it, with no mark.
    w = trace(*start, "drop 1", "restart/timeout", "dispatch", "drop 2", "restart/timeout", "dispatch",
              "drop 3", "restart/timeout", "dispatch", "serve 4", "deliver 4", server=Server(mark=None),
              client=Client(keeps=False, fresh=True, synced=None))
    assert (w.client.phase, w.client.sends, w.client.keeps, w.client.fresh, w.client.synced) == \
        ("creating", ATTEMPT_BUDGET, True, True, None)
    w = step(w, "dispatch")
    assert (w.client.phase, w.client.stage, w.client.result, w.wire) == ("stalled", "creating", "budget", ())
    w = step(step(w, "resume"), "dispatch")
    assert ([(m.kind, m.rid, m.mark) for m in w.wire], w.client.sends, w.client.bare) == \
        ([("create", "c1", None)], 1, True)

    # Three probes refused, so the create goes as the fourth request, uncovered and with no mark, and is
    # refused too: a 503 is not applied, so the create stays to be sent again, nothing in doubt; its budget
    # is spent, so the next dispatch stalls, and a resume sends it again.
    w = trace(*start, "busy 1", "deliver 1", "dispatch", "busy 2", "deliver 2", "dispatch", "busy 3", "deliver 3",
              "dispatch", "busy 4", "deliver 4", client=Client(keeps=False, fresh=True, synced=None))
    assert (w.client.phase, w.client.sends, w.client.covered, w.client.bare, w.client.unresolved, w.wire) == \
        ("creating", ATTEMPT_BUDGET, False, True, False, ())
    w = step(w, "dispatch")
    assert (w.client.phase, w.client.stage, w.client.result, w.wire) == ("stalled", "creating", "budget", ())
    w = step(step(w, "resume"), "dispatch")
    assert ([(m.kind, m.rid) for m in w.wire], w.client.sends) == ([("create", "c1")], 1)

    # A probe lost and two refused, so the create goes as the fourth request, uncovered; its answer is lost
    # while another Note's write sets the flag. The restart takes it as any lost answer, still uncovered: a
    # flag set after a send covers none sent before. With its budget spent, the next dispatch stalls.
    w = trace(*start, "drop 1", "restart/timeout", "dispatch", "busy 2", "deliver 2", "dispatch", "busy 3",
              "deliver 3", "dispatch", "drop 4", "elsewhere", "restart/timeout", **fresh)
    assert (w.client.phase, w.client.sends, w.client.keeps, w.client.covered, w.client.unresolved, w.client.live) == \
        ("creating", ATTEMPT_BUDGET, True, False, True, None)
    w = step(w, "dispatch")
    assert (w.client.phase, w.client.stage, w.client.result, w.wire) == ("stalled", "creating", "budget", ())

    # A mark held, the probe lost, then an older server answers the second with a plain 404: the flag is
    # clear, still fresh. The dispatch sends the create, uncovered, and clears fresh.
    w = trace(*start, "drop 1", "restart/timeout", "dispatch", "serve 2", "deliver 2", server=Server(modern=False),
              **fresh)
    assert (w.client.phase, w.client.sends, w.client.keeps, w.client.fresh, w.client.covered) == \
        ("creating", 2, False, True, True)
    w = step(w, "dispatch")
    assert ([(m.kind, m.rid) for m in w.wire], w.client.sends, w.client.covered, w.client.fresh) == \
        ([("create", "c1")], 3, False, False)

    # A held lookup finds the create's own ID landed on a node since purged: the create made the node before
    # the backup, a peer purged it, the server was restored; the copy sent again is replayed, the node shown
    # none, under the new mark, which a sync learns. Held, the node read again is a 404; the lookup's hit is
    # the ID's landing, and the node gone: the ID is dead, a hand-off, the head "404".
    restore = Bounds(peers=1, restores=1)
    w = trace(*start, "serve 1", "drop 1", "peer purge", "backup", "restore", "restart/timeout", "dispatch",
              "serve 2", "deliver 2", "sync", "serve 0", "deliver 0", "dispatch", "serve 3", "deliver 3", "dispatch",
              "serve 4", bounds=restore)
    assert (w.client.phase, w.client.held, w.client.detail, [(m.kind, m.rid, m.data[1]) for m in w.wire]) == \
        ("looking", True, "none", [("found", "c1", None)])
    w = step(w, "deliver 4", restore)
    assert (w.client.phase, w.client.held, w.client.detail, w.client.outcome) == ("handoff", False, "404", ("c1", 1))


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
        elif c.sync_stalled and w.strips:
            break            # the mark cannot be read through this proxy: the sync stalls, for the person (S2-C)
        elif c.sync_stalled:
            event = "resume sync"
        elif c.suspect is not None:
            event = "sync"   # a sync due: its read first
        elif c.phase == "review" and c.result == Review("settled"):
            event = "recheck"  # a settled review decided nothing: the re-check decides, as the oracle says (H1)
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
OLD = tuple(replace(s, modern=False, mark=None) for s in SEEDS)
# A fresh client, which probes before its first create: it holds no mark yet.
FRESH = World(client=Client(keeps=False, fresh=True, synced=None), flagged=False)


def explore(depth, bounds, seeds=None):
    DECISIONS.clear()
    REVIEWS.clear()
    RESTORES.clear()
    # With the ID: the flag set, as after an earlier write; and a fresh client, which probes.
    seeds = seeds() if seeds else [World(server=s) for s in SEEDS] + [FRESH]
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
    return len(paths), transitions, reached, Counter(DECISIONS) + Counter(
        {("after the restore", k): n for k, n in RESTORES.items()}), Counter(REVIEWS)


MIDFLIGHT_DEPTH = 5
LATE_DEPTH = 4
PHASES = {"empty", "queued", "stalled", "established", "merging", "review", "handoff", "refused"} | set(LIVE)
OLD_PHASES = PHASES  # rule 9 runs after the upgrade too: a refusal always gives its ID up (D1)
# A child refused for its parent while a copy may land, then saved again: before
# the folder is made, after the copy made the node, and once the new create's
# 412 is answered; and, on a server without the ID, a lost 201. Built when
# explored, not on import, so a broken check fails the exploration, not every importer.
REFUSED_CHILD = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                 "serve 2", "deliver 2", "save B")
MIDFLIGHT = ((REFUSED_CHILD, Server(parent_valid=False)),
             (REFUSED_CHILD + ("folder made", "serve 1"), Server(parent_valid=False)),
             (REFUSED_CHILD + ("folder made", "serve 1", "dispatch", "serve 3", "deliver 3"), Server(parent_valid=False)),
             (("capture", "connect", "dispatch", "serve 1", "drop 1", "restart/timeout"), Server(modern=False)),
             # Without the ID: the refused child's copy lands, unstamped; after the upgrade the
             # flag is set elsewhere, so the next create is covered, and its echoed 412 is answered.
             (REFUSED_CHILD + ("folder made", "serve 1", "upgrade", "elsewhere", "dispatch", "serve 3", "deliver 3"),
              Server(parent_valid=False, modern=False)))


def midflight_seeds():
    seeds = [trace(*events, server=server) for events, server in MIDFLIGHT]
    # A refused child whose copy may still land, and meanwhile a node another
    # device made under our ID: x1 can now never land, and its lookup must say so.
    w = trace(*REFUSED_CHILD, server=Server(parent_valid=False))
    return seeds + [replace(w, server=replace(w.server, node=Node(Payload(body="by another device"))))]


def duplicate(w, rid):
    """A proxy sends a create of ours again: a copy on the wire the client never sent."""
    return replace(w, wire=w.wire + (Message("create", 1, NOTE_ID, dict(w.requests)[rid], rid),))


# Round 10: answers that arrive late. A proxy's duplicate of the given-up c1, replayed at rest,
# in Looking, with a successor out, and after an upgrade; the review's f2 trace; and the fallback's
# adopt with given-up IDs held (the review's seeds: c1 made the node, c2 did, after the upgrade).
LANDED = REFUSED_CHILD + ("folder made", "serve 1", "drop 1")
FALLBACK = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch", "serve 2",
            "deliver 2", "folder made")


def late_seeds():
    refused = Server(parent_valid=False)
    old = Server(parent_valid=False, modern=False)
    return [duplicate(trace(*LANDED, server=refused), "c1"),
            duplicate(trace(*LANDED, "dispatch", "serve 3", "deliver 3", "dispatch", server=refused), "c1"),
            duplicate(trace(*LANDED, "dispatch", server=refused), "c1"),
            duplicate(trace(*REFUSED_CHILD, "folder made", "upgrade", "serve 1", "drop 1", "dispatch", server=old), "c1"),
            trace("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch", "serve 2",
                  "folder made", "serve 1", server=refused),
            trace(*FALLBACK, "serve 1", "drop 1", "retry", "dispatch", "restart/timeout", "dispatch", "serve 3",
                  "serve 4", server=old),
            trace(*FALLBACK, "drop 1", "retry", "dispatch", "serve 3", "drop 3", "restart/timeout", "dispatch",
                  "serve 4", server=old),
            trace(*FALLBACK, "serve 1", "drop 1", "retry", "upgrade", "dispatch", "restart/timeout", "dispatch",
                  "serve 3", server=old),
            # Round 11. An identity review whose own create's 201 is still on its way (the review's r3).
            trace("capture", "connect", "dispatch", "restart/timeout", "dispatch", "serve 1", "serve 2",
                  "peer edit", "deliver 2", server=Server(modern=False)),
            # c1 made the node under the Project; the file moved it to the top; its 201 on its way (r7).
            trace(*REFUSED_CHILD[:-1], "parent none", "dispatch", "folder made", "serve 1", server=refused),
            # Reading revision 1 after a replay, while the first copy's 201 is still on its way.
            trace("capture", "connect", "dispatch", "restart/timeout", "dispatch", "serve 1", "peer edit", "serve 2",
                  "deliver 2", server=Server()),
            # Round 13. A review unresolved: the given-up c1, not found, landed unstamped; c2 carries tags
            # the client cannot fold; c1's 201 on its way: no acknowledgment from c2's tags (D4).
            trace("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch", "serve 2",
                  "deliver 2", "save B", "tags future", "folder made", "serve 1", "upgrade", "elsewhere", "dispatch",
                  "serve 3", "deliver 3", "dispatch", "serve 4", "deliver 4", server=old)]


def old_seeds():
    return [World(server=s, client=Client(keeps=False, synced=None), flagged=False) for s in OLD] + \
        [replace(FRESH, server=Server(modern=False, mark=None))]


# M1r2: a backup, then `techo restore` from it, a fresh mark. The backup at the start; the server
# review's case, a backup holding our create whose answer was lost (it must not be called lost, nor
# made twice); a refused child with a copy out; a 412 to a node none of ours made.
RESTORE = Bounds(peers=1, refusable=False, restores=1)


def restore_seeds():
    bounds = Bounds(peers=1, restores=1)
    return [trace("capture", "connect", "backup", bounds=bounds),
            trace("capture", "connect", "dispatch", "serve 1", "drop 1", "backup", bounds=bounds),
            # S1-A (the M1r2 review, round 3): our create made the node after the backup, its 201 delayed, a
            # copy out. The restore refuses the copy, a sync falls due, then the replaced database's 201 arrives.
            trace("capture", "connect", "backup", "dispatch", "serve 1", "restart/timeout", "dispatch", bounds=bounds),
            trace("backup", *REFUSED_CHILD, server=Server(parent_valid=False), bounds=bounds),
            trace("backup", "capture", "connect", "dispatch", "serve 1", "deliver 1",
                  server=Server(node=Node(Payload(title="Other"))), bounds=bounds)] + [
        # Both sides of the restore, either order (M1r2's review, round 2): a copy answered before it, one
        # still to serve after it; a client holding the mark, and one holding none yet.
        trace("capture", "connect", "backup", "dispatch", "restart/timeout", "dispatch", "serve 1", "restore",
              client=client, bounds=bounds) for client in (Client(), Client(synced=None))]


# Round 3 (S2-C, S3-3): a proxy strips Techo-Mark from the sync's read only, or from every answer, after the
# client learnt a mark. A create out across a restore: the sync's reads show no mark, and the sync stalls,
# visibly, with nothing settled meanwhile.
STRIPS = Bounds(peers=0, refusable=False, restores=1)


def strip_seeds():
    seeds = []
    for strips in ("sync", "all"):
        w = World(server=Server(), client=Client(), flagged=True, strips=strips)
        for event in ("capture", "connect", "backup", "dispatch"):
            w = step(w, event, STRIPS)
        seeds.append(w)
    return seeds


# M1r4: a hold interrupted (restore-mark.md). A create held after a restore (rule 5), its node's read out,
# or its lookup, met by what is not one of the hold's own answers: a timeout, every fault (a 401 among
# them), a save of each field, a crash, and a second restore from the same backup. Each leaves it held and
# starts the hold again from its read; the drains carry each to its end.
HOLD_EVENTS = ("capture", "connect", "backup", "dispatch", "restore", "serve 1", "deliver 1", "sync", "serve 0",
               "deliver 0", "dispatch")
HELD = Bounds(peers=0, refusable=False, restores=2)


def held_seeds():
    w = looking = trace(*HOLD_EVENTS, bounds=HELD)
    for event in ("serve 2", "deliver 2", "dispatch"):
        looking = step(looking, event, HELD)
    assert [(s.client.phase, s.client.held) for s in (w, looking)] == [("checking", True), ("looking", True)]
    return [w, looking]


EXPLORATIONS = (("with the ID, every peer action, refusal and fault", 7, FULL, PHASES, None),
                ("without the ID, every peer action, refusal and fault", 6, FULL, OLD_PHASES, old_seeds),
                ("mid-flight, a refused child saved again, two peer actions and every fault", MIDFLIGHT_DEPTH,
                 Bounds(peers=2), PHASES - {"empty", "probing"}, midflight_seeds),
                ("answers late, two peer actions and every fault", LATE_DEPTH, Bounds(peers=2),
                 PHASES - {"empty", "probing"}, late_seeds),
                ("a backup and a restore, one peer action and every fault", 5, RESTORE,
                 PHASES - {"empty", "probing"}, restore_seeds),
                ("a proxy that strips the mark from the sync's read, or from every answer, across a restore, "
                 "every fault", 7, STRIPS, {"creating", "established", "stalled"}, strip_seeds),
                ("a hold met by a timeout, every fault, a save, a crash or a second restore", 6, HELD,
                 {"checking", "looking", "stalled", "creating", "established"}, held_seeds))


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
        restored = Counter({k: n for k, n in decisions.items() if k[0] == "after the restore"})
        print(f"  Decisions, each as the oracle says: {summary(decisions - restored)}.")
        print(f"  Reviews by reason: {summary(reviews)}.")
        if restored:
            print(f"  After the restore, each held to the mark's checks: {summary(restored)}.")
    print(f"Bounds: {len(SEEDS)} initial server configurations with the flag set, each with the ID and "
          f"without (the flag clear, and the server upgraded once at most), and a fresh client on an empty "
          f"server of each kind, with "
          f"{FULL.peers} peer action to depth {EXPLORATIONS[0][1]}; {len(midflight_seeds())} mid-flight seeds with "
          f"2 peer actions to depth {MIDFLIGHT_DEPTH}; {len(late_seeds())} late-answer seeds (a proxy's duplicate "
          f"of a given-up create, the review's f2 trace, the fallback's adopt with given-up IDs held) with "
          f"2 peer actions to depth {LATE_DEPTH}; {len(restore_seeds())} restore seeds with a backup and one "
          f"`techo restore`, 1 peer action and every fault to depth {EXPLORATIONS[4][1]}; 2 seeds of a create held "
          f"after a restore, its node's read out and its lookup, with every fault, saves, crashes and a second "
          f"restore from the same backup to depth {EXPLORATIONS[6][1]}; recovery settles in fewer than {RECOVERY_BOUND} steps "
          f"from every state. Attempt budget {ATTEMPT_BUDGET} requests between resumes; a request is sent only "
          f"while fewer than {WIRE} messages, requests and answers together, are on the wire.")
