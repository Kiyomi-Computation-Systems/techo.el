"""Slice 0h: the client's incoming core, as pure functions. Python 3.10+.

The design is incoming.md; the guide's facts it rests on are in
feed-contract.md. This module is the functional core the worker will call:
it reads a feed page, a node read, a links read or an answer to our own
write, and returns the new durable record and the events the per-node
machines (note-upload.md, note-create.md, operations.md) take. It does no
I/O. A malformed page raises `Refused` and changes nothing.

What the record holds, per scope (identity.md):

- the epoch, which every request carries and every answer must match;
- the cursor, opaque text stored as received, never parsed or built;
- the last consumed seq and whether the feed is caught up;
- heads, each the newest bodyless node seen, with its fingerprint
  (revision, updated) and its snapshot;
- bodies, each with the revision of the read that supplied it;
- the edge cache, (source, type, target);
- links owed: a source whose outgoing links must be read, with the fence,
  the consumed seq when the read was sent (None until sent);
- touched: the edges a page changed since their source's read was sent;
- tombstones: a node purged in this epoch, by the feed ("feed") or by a
  read's 404 that the feed has not yet confirmed ("read");
- our requests that may land or whose landing no page has carried yet,
  each with the revision and `updated` its applied answer gave; a purge
  retires none of them (a restore can bring the node back);
- the nodes a rebuild left to settle;
- the restore mark synced to (M1r2, restore-mark.md): the mark this epoch's
  answers show, and the marks synced away from, whose late answers settle
  nothing.
"""

from dataclasses import dataclass, replace

CURSOR_MAX = 65536    # bytes of cursor text the store keeps; longer is refused
NO_LINK = "absent"    # an item of an op that has no `link` member
LINK_OPS = frozenset({"link", "unlink"})
# The ops that make a new revision of their node. A link changes none, and an
# op the client does not know may not either, so neither is used to judge a
# revision's maker.
REVISION_OPS = frozenset({"create", "update", "restore", "archive", "unarchive", "trash",
                          "untrash", "move", "tags", "done", "wontdo", "reopen", "purge"})


class Refused(ValueError):
    """A page the client cannot take: it changes nothing, and the cursor stays."""


@dataclass(frozen=True)
class Head:
    id: str
    revision: int
    updated: int          # with revision, the lineage fingerprint
    snapshot: int = 0     # newest kept content's revision; 0 when unknown (a node read has none)
    meta: object = ""     # every other bodyless field (kind, state, parent, title, content
                          # type, props, tags) as one value; the model uses (tags, place)


@dataclass(frozen=True)
class Body:
    id: str
    answer: int           # the revision of the answer that supplied the text
    text: str


@dataclass(frozen=True)
class Item:
    seq: int
    op: str
    id: str
    revision: int
    node: Head | None
    link: object = NO_LINK     # (type, target) on link and unlink; None on a legacy row
    request: str | None = None


@dataclass(frozen=True)
class Page:
    cursor: object
    latest: int
    items: tuple = ()


@dataclass(frozen=True)
class Own:
    """A request of ours that may land, or landed with no page carrying it yet."""
    request: str
    id: str
    revision: int = 0     # what its applied answer said; 0 while none has
    updated: int = 0
    link: bool = False    # a link's PUT or DELETE: its answer names no revision


@dataclass(frozen=True)
class Client:
    epoch: int = 0
    cursor: object = None
    seq: int = 0
    caught_up: bool = False
    heads: tuple = ()
    bodies: tuple = ()
    edges: frozenset = frozenset()
    links: tuple = ()               # (source, fence or None)
    touched: frozenset = frozenset()
    tombs: tuple = ()               # (id, "feed" or "read")
    own: tuple = ()
    settle: frozenset = frozenset()
    mark: object = None             # the mark synced to: this epoch's answers'; None while none showed one
    left: frozenset = frozenset()   # marks synced away from: a late answer showing one settles nothing
    suspect: object = None          # an answer showed this mark, not the one synced to: a sync is due, and
                                    # its own read decides (rule 3); None: none due; UNSHOWN: none shown
    sync_sends: int = 0             # the sync's reads sent since it fell due or was resumed
    sync_stalled: bool = False      # the sync's reads read no mark, the budget spent: the person resumes


def _sorted(mapping):
    return tuple(mapping[k] for k in sorted(mapping))


def head_of(client, node):
    return next((h for h in client.heads if h.id == node), None)


def body_of(client, node):
    return next((b for b in client.bodies if b.id == node), None)


def tomb_of(client, node):
    return dict(client.tombs).get(node)


def body_needed(client):
    """Nodes whose body must be read: none held, or the snapshot is past
    the answer that supplied it (the guide, "Keeping a copy", rule 3). A
    tombstoned node is read no more."""
    tombs = dict(client.tombs)
    bodies = {b.id: b for b in client.bodies}
    return frozenset(h.id for h in client.heads if h.id not in tombs
                     and (h.id not in bodies or h.snapshot > bodies[h.id].answer))


def links_needed(client):
    """Sources whose outgoing links are owed, read or not yet sent."""
    tombs = dict(client.tombs)
    return frozenset(s for s, _ in client.links if s not in tombs)


def provisional(client):
    """Our writes an applied answer showed landed, that no page has carried."""
    return frozenset(o.request for o in client.own if o.revision)


def appliable(client, node):
    """NODE's head and body make one target the incoming apply may take:
    both held, the body read at or after the head's snapshot (a node read
    folds its metadata into the head, so the head is never older than the
    body: T1), no tombstone, no settle, and no landing of ours on it that no
    page has carried. Until a page carries it, our write's answer may be
    from a lineage the server has lost, and a target built from it would mix
    two."""
    held, body = head_of(client, node), body_of(client, node)
    return (held is not None and body is not None and held.snapshot <= body.answer
            and node not in dict(client.tombs) and node not in client.settle
            and not any(o.id == node and o.revision for o in client.own))


def drained(client):
    """No obligation left: caught up, no body or links owed, no read
    awaiting the feed, no settle, no landing unconfirmed."""
    return (client.caught_up and not body_needed(client) and not client.links
            and not any(how == "read" for _, how in client.tombs)
            and not client.settle and not provisional(client))


def _two_updated(held, revision, updated):
    """The fingerprint: HELD, a head, at REVISION with another `updated`.
    One revision with two `updated` values is two lineages. UPDATED 0 is an
    answer that did not show it: it proves nothing."""
    return held is not None and updated and held.revision == revision and held.updated != updated


def _broken(heads, feed_tombs, own, item):
    """True when ITEM cannot follow what the client saw in one lineage:
    a node the feed purged is back; one revision with two `updated`; a
    revision our own write made, made by another request; or our request
    on another revision."""
    node = item.node
    if node is not None:
        if item.id in feed_tombs:
            return True
        if _two_updated(heads.get(item.id), node.revision, node.updated):
            return True
    if item.op in REVISION_OPS:
        for o in own:
            if not o.revision:
                continue
            if o.id == item.id and o.revision == item.revision and o.request != item.request:
                return True
            if o.request == item.request and o.revision != item.revision:
                return True
    return False


def accept_page(client, epoch, after, page, since=frozenset()):
    """Take one feed page asked with AFTER in EPOCH, when SINCE (our
    `provisional` landings) were already answered. Returns (client,
    events). A stale answer (another epoch, or not asked from the stored
    cursor) changes nothing. A page that proves a rollback changes nothing
    and returns the event ("rollback",): the shell starts again."""
    if epoch != client.epoch or after != client.cursor:
        return client, ()
    if not isinstance(page.cursor, str) or not page.cursor or len(page.cursor.encode()) > CURSOR_MAX:
        raise Refused("cursor missing or too long")
    sequences = tuple(item.seq for item in page.items)
    if sequences != tuple(range(client.seq + 1, client.seq + 1 + len(sequences))):
        raise Refused("sequence gap or disorder")
    last = sequences[-1] if sequences else client.seq
    if page.latest < client.seq:
        return client, (("rollback",),)       # rows we consumed are gone
    if last > page.latest or (not sequences and page.latest > client.seq):
        raise Refused("sequence above latest")
    for item in page.items:
        node = item.node
        if node is not None and (node.id != item.id or not 0 < node.snapshot <= node.revision
                                 or item.revision > node.revision):
            raise Refused("node identity, snapshot or revision")
        if item.op in LINK_OPS and item.link is NO_LINK:
            raise Refused("a link item without its link")

    heads = {h.id: h for h in client.heads}
    bodies = {b.id: b for b in client.bodies}
    edges = set(client.edges)
    links = dict(client.links)
    touched = set(client.touched)
    tombs = dict(client.tombs)
    own = list(client.own)
    events = []
    for item in page.items:
        feed_tombs = {k for k, how in tombs.items() if how == "feed"}
        if _broken(heads, feed_tombs, own, item):
            return client, (("rollback",),)
        mine = next((o for o in own if o.request is not None and o.request == item.request), None)
        if mine is not None:
            own.remove(mine)
            events.append(("landed", item.request, item.id, item.revision, item.node))
        if item.node is None:
            if tombs.get(item.id) != "feed":
                events.append(("purged", item.id))
            tombs[item.id] = "feed"
            heads.pop(item.id, None)
            bodies.pop(item.id, None)
            edges = {e for e in edges if item.id not in (e[0], e[2])}
            links.pop(item.id, None)
            touched = {e for e in touched if e[0] != item.id}
            continue
        if tombs.get(item.id) == "read":
            # The 404 was not this lineage's purge: the feed shows the node.
            del tombs[item.id]
        node = item.node
        held = heads.get(item.id)
        if held is None and item.op != "create":
            links.setdefault(item.id, None)
        if held is None or node.revision > held.revision:
            heads[item.id] = node
            events.append(("changed", item.id))
        else:
            heads[item.id] = replace(held, snapshot=max(held.snapshot, node.snapshot))
        if item.op in LINK_OPS:
            if item.link is None:
                links.setdefault(item.id, None)
            else:
                kind, target = item.link
                edge = (item.id, kind, target)
                if item.op == "link" and tombs.get(target) != "feed":
                    edges.add(edge)
                else:
                    edges.discard(edge)
                if links.get(item.id) is not None:
                    touched.add(edge)
    if sequences:
        cursor = page.cursor
        caught_up = last >= page.latest
    else:
        # An empty page gives the `after` back: the stored cursor stays.
        cursor = page.cursor if client.cursor is None else client.cursor
        caught_up = True
    if caught_up:
        # Caught up past a read's 404 with no purge row: it was no purge here.
        tombs = {k: how for k, how in tombs.items() if how != "read"}
        # A landing of ours that a caught-up page asked after its answer does
        # not carry: that page holds every row up to then, so the row is gone.
        if any(o.revision and o.request in since for o in own):
            return client, (("rollback",),)
    return replace(client, cursor=cursor, seq=last, caught_up=caught_up,
                   heads=_sorted(heads), bodies=_sorted(bodies), edges=frozenset(edges),
                   links=tuple(sorted(links.items(), key=lambda kv: kv[0])),
                   touched=frozenset(touched), tombs=tuple(sorted(tombs.items())),
                   own=tuple(own)), tuple(events)


def accept_node(client, epoch, node, text, floor=0):
    """Take a node read's answer (the node with its body) asked in EPOCH,
    when the head held was at revision FLOOR. Its metadata is folded into
    the head when newer; its body replaces an older one. An answer below
    FLOOR proves a rollback: the server held FLOOR before the read was
    sent. Returns (client, events)."""
    if epoch != client.epoch or node.id in dict(client.tombs):
        return client, ()
    if node.revision < floor:
        return client, (("rollback",),)
    heads = {h.id: h for h in client.heads}
    held = heads.get(node.id)
    if _two_updated(held, node.revision, node.updated):
        return client, (("rollback",),)
    events = ()
    if held is None or node.revision > held.revision:
        heads[node.id] = replace(node, snapshot=held.snapshot if held else 0)
        events = (("changed", node.id),)
    bodies = {b.id: b for b in client.bodies}
    if node.id not in bodies or node.revision > bodies[node.id].answer:
        bodies[node.id] = Body(node.id, node.revision, text)
    return replace(client, heads=_sorted(heads), bodies=_sorted(bodies)), events


def node_gone(client, epoch, node):
    """A node or links read answered 404 `not_found`: purged, the guide
    says. Reads of it stop; the feed's purge row confirms it, and a page
    that catches up without one says the 404 was not this lineage's."""
    if epoch != client.epoch or node in dict(client.tombs):
        return client
    tombs = dict(client.tombs)
    tombs[node] = "read"
    return replace(client, tombs=tuple(sorted(tombs.items())), caught_up=False)


def links_sent(client, source):
    """A read of SOURCE's outgoing links goes out: its fence is the
    consumed seq now."""
    links = dict(client.links)
    links[source] = client.seq
    return replace(client, links=tuple(sorted(links.items(), key=lambda kv: kv[0])),
                   touched=frozenset(e for e in client.touched if e[0] != source))


def accept_links(client, epoch, source, fence, edges):
    """Take SOURCE's outgoing links, read in EPOCH with FENCE (all pages,
    staged). The answer replaces the source's edges, but an edge a page
    changed since the fence keeps what the page said, and an edge to a
    purged node is never taken. Pages accepted meanwhile never make it
    wait: the fence is per source."""
    if epoch != client.epoch or dict(client.links).get(source, -1) != fence:
        return client
    if source in dict(client.tombs):
        return client
    if any(edge[0] != source for edge in edges):
        raise Refused("links of another source")
    feed_tombs = {k for k, how in client.tombs if how == "feed"}
    mine = {e for e in client.touched if e[0] == source}
    kept = {e for e in client.edges if e[0] != source or e in mine}
    taken = {e for e in edges if e[2] not in feed_tombs and e not in mine}
    links = dict(client.links)
    del links[source]
    return replace(client, edges=frozenset(kept | taken),
                   links=tuple(sorted(links.items(), key=lambda kv: kv[0])),
                   touched=frozenset(client.touched - mine))


def freeze(client, request, node, link=False):
    """A request of ours goes out (LINK: a link's PUT or DELETE): until its
    fate is known, a page that carries it tells us it landed."""
    if any(o.request == request for o in client.own):
        return client
    return replace(client, own=client.own + (Own(request, node, link=link),))


def answered(client, epoch, request, revision, updated, echoes=True):
    """Our request, sent in EPOCH, has an applied answer (a 200, a replay,
    a lookup's found) saying it made REVISION, with `updated` UPDATED (0
    when the answer did not show it). The landing is provisional until a
    page carries its row. Sent before a rebuild, the answer is true of a
    lineage that may be gone: no provisional landing, and its node is
    settled again. On a server that does not echo request IDs (0c's flag
    clear, ECHOES false) no row will carry it: the record goes, and no
    landing is provisional. A link's answer names no revision: it is never
    taken here (`link_answered`). Returns (client, events)."""
    own = list(client.own)
    mine = next((o for o in own if o.request == request), None)
    if mine is None or mine.link:
        return client, ()
    if epoch != client.epoch:
        return replace(client, settle=client.settle | {mine.id}), ()
    if _two_updated(head_of(client, mine.id), revision, updated):
        return client, (("rollback",),)
    if not echoes:
        return forget(client, request), ()
    own[own.index(mine)] = replace(mine, revision=revision, updated=updated)
    return replace(client, own=tuple(own), caught_up=False), ()


def link_answered(client, request, status):
    """A link's PUT or DELETE answered STATUS. A PUT's 200 (the link was
    there) and a DELETE's 404 (none was) keep no ID on the server, so no row
    will ever carry the request: it is retired now. A 201 or a 204 made a
    change whose row will carry it: the page retires it."""
    mine = next((o for o in client.own if o.request == request), None)
    if mine is None or not mine.link or status not in (200, 404):
        return client
    return forget(client, request)


def forget(client, request):
    """The per-node machine settled REQUEST as never landing."""
    return replace(client, own=tuple(o for o in client.own if o.request != request))


SYNC_BUDGET = 4     # sync reads sent with no mark read before the sync stalls, for the person to resume
UNSHOWN = -1        # a sync due with no mark shown: a 412 restored a proxy stripped, to a write with the mark


def seen_mark(client, mark):
    """The restore mark's rules 3 and 4 (restore-mark.md), for any answer the
    client takes, before anything else, from the answer's MARK alone. Returns
    (client, verdict): "take", the answer goes the way it always did (it shows
    the mark synced to, or none at all, which is not covered, so judged as
    before); "drop", it shows a mark synced away from, late from the database a
    restore replaced: it settles nothing; or "sync", it shows another mark, or
    the first: it may be late, so its mark is not taken and it settles
    nothing; a sync is due, and its own read decides (`synced_read`). While
    a sync is due every answer is "drop": the client does not know which
    database is serving, so none settles anything, whatever mark it shows."""
    if client.suspect is not None:
        return client, "drop"
    if mark is None:
        return client, "take"
    if mark in client.left:
        return client, "drop"
    if mark != client.mark:
        return replace(client, suspect=mark), "sync"
    return client, "take"


def stripped_restored(client, sent):
    """A 412 restored whose mark a proxy stripped, to our write whose copies
    carried SENT: with the mark synced to, the database's is another, a sign
    of a restore with no mark to read: a sync is due ("sync"). With an older
    mark, any database refuses it: settled by the restore's own settle
    ("drop")."""
    if client.suspect is None and sent == client.mark:
        return replace(client, suspect=UNSHOWN), "sync"
    return client, "drop"


def sync_sent(client):
    """The sync's read goes, counted: True. Past its budget the sync stalls
    instead, for the person to see and resume: False."""
    if client.sync_sends >= SYNC_BUDGET:
        return replace(client, sync_stalled=True), False
    return replace(client, sync_sends=client.sync_sends + 1), True


def sync_resumed(client):
    """The person resumes a stalled sync: its reads go again, a new budget."""
    return replace(client, sync_stalled=False, sync_sends=0)


def leave(left, shown, synced, mark):
    """The marks left once the sync's read showed MARK: the one the answer that
    brought the sync SHOWED and the one SYNCED to before, unless either is
    MARK, the database's now. One rule for the first mark, the same mark and
    a restore (restore-mark.md, `write-marks-left`)."""
    return frozenset((left | {shown, synced}) - {mark, None, UNSHOWN})


def synced_read(client, mark):
    """The sync's own read, sent after the answer that showed another mark was
    received, so served after it: MARK, the database's since. Returns (client,
    verdict): "late", it is the mark synced to: that answer came from a
    database a restore replaced, its mark is left; "first", none was held:
    the client starts again under it (`rebuild`), so what it held from before
    the mark is read again (rule 1); "restored", another: start again under it.
    "none" when no sync is due or the read shows no mark: nothing decided;
    the read goes again within its budget (`sync_sent`)."""
    if client.suspect is None or mark is None:
        return client, "none"
    c = replace(client, suspect=None, left=leave(client.left, client.suspect, client.mark, mark), sync_sends=0,
                sync_stalled=False)
    if mark == client.mark:
        return c, "late"
    return c, "first" if client.mark is None else "restored"


def held_back(client, marks):
    """Rule 5: the requests of ours held back after a sync, from MARKS, each
    request's (ID, the mark its copies carried): every copy carried a mark this
    database refuses. Their unknown_request is final; a copy with no mark
    could still land, so it is never held."""
    return frozenset(request for request, mark in marks if mark is not None and mark in client.left)


def rebuild(client, bases, mark=None):
    """Start again in a new epoch, on a 410, a proven rollback or an answer
    showing another restore MARK: the remote cache goes, every old answer is
    fenced off by the epoch, our requests are kept with what their answers
    said forgotten (that lineage is gone), and every node in BASES (a base the
    per-node machines hold) must be settled before its next write. A new mark
    is the one synced to, and the old one is left. Local files and saves are
    not here: nothing local changes."""
    own = tuple(Own(o.request, o.id) for o in client.own)
    left = client.left | ({client.mark} if mark is not None and client.mark not in (None, mark) else set())
    return Client(epoch=client.epoch + 1, own=own, settle=frozenset(bases),
                  mark=client.mark if mark is None else mark, left=left)


def begin_scan(client, epoch, cursor, seq):
    """Scan-plus-replay: `GET /v1/changes/latest` answered CURSOR and SEQ
    before the first list page. The replay starts there."""
    if epoch != client.epoch or client.cursor is not None or client.seq:
        return client
    return replace(client, cursor=cursor, seq=seq)


def accept_listing(client, epoch, nodes):
    """A page of `GET /v1/nodes?state=...` (active, archived or trashed):
    heads without bodies, each owing its body and its outgoing links."""
    if epoch != client.epoch:
        return client, ()
    heads = {h.id: h for h in client.heads}
    links = dict(client.links)
    tombs = dict(client.tombs)
    for node in nodes:
        if node.id in tombs:
            continue
        held = heads.get(node.id)
        if _two_updated(held, node.revision, node.updated):
            return client, (("rollback",),)
        if held is None or node.revision > held.revision:
            heads[node.id] = replace(node, snapshot=held.snapshot if held else 0)
        links.setdefault(node.id, None)
    return replace(client, heads=_sorted(heads),
                   links=tuple(sorted(links.items(), key=lambda kv: kv[0]))), ()


def settled(client, node):
    return replace(client, settle=client.settle - {node})


@dataclass(frozen=True)
class Base:
    """What a per-node machine agreed with the server, as settle needs it:
    every field the node answer gave, but `updated` and the revision kept
    apart."""
    revision: int
    updated: int          # 0 when no answer showed it
    snapshot: int         # the revision whose copy holds its body; 0 when unknown
    body: object          # what every copy keeps: title, body, props, content type
    tags: object          # copies keep them too
    place: object         # what no copy keeps: kind, state, parent
    request: str | None = None   # our write that made it, when it was ours
    mark: object = None   # the mark of the answer it was read in (M1r2, rule 1); None: none shown


def settle(base, head, current, found, copy, latest, frozen, kept=(), held=frozenset()):
    """Decide a node a rebuild left to settle (incoming.md, "Settling after
    a rebuild").

    HEAD is the node read in the new epoch, CURRENT its (body, tags, place);
    HEAD None means the node is not in this lineage. FOUND maps each request
    ID of ours on the node that the lookup was asked to (revision found or
    None, the head's revision when it was asked). FROZEN is the frozen
    request's ID or None; KEPT every other ID of ours the node keeps (given
    up, or kept on a Dead node). COPY is `/revisions/{base.snapshot}`'s
    (body, tags), "404", or None if not read. LATEST is the latest local
    save, (body, tags, place). HELD: the IDs held back after the restore
    mark changed (`held_back`, rule 5): their lookup comes before anything
    is sent again, and its unknown_request is final.

    Returns one of:
      "dead"       the node is not in this lineage;
      "confirmed"  the base stands as it is, its revision safe as If-Match:
                   carry on, resending a frozen request as it is;
      ("landed", request, revision)  a request of ours is in this lineage,
                   the newest of ours there: the per-node machine recovers
                   it, as from a replay;
      "adopt"      take the head as the base: nothing of ours is lost;
      "merge"      the base's revision is not safe as If-Match, but its value
                   is proven for every field the latest save changed: the
                   per-node machine merges base, save and head, as after a
                   final 412, and the head becomes the base;
      "review"     nothing proves it;
    or the read to make next: ("lookup", request) or ("copy", revision).
    A lookup that found nothing counts only if asked after a read of the
    head it is judged with ("Giving a request up"): else it is asked again.
    """
    if head is None:
        return "dead"
    whole = (base.body, base.tags, base.place)
    if head.revision == base.revision and base.updated and head.updated == base.updated and frozen not in held:
        return "confirmed"
    asks = tuple(dict.fromkeys(r for r in (frozen, base.request, *kept) if r is not None))
    for request in asks:
        answer = found.get(request)
        if answer is None or (answer[0] is None and answer[1] != head.revision):
            return ("lookup", request)
    landings = [(found[r][0], r) for r in asks if found[r][0] is not None]
    if landings:
        revision, request = max(landings)
        if request == base.request and revision == base.revision:
            return "confirmed"
        if request != base.request:
            return ("landed", request, revision)
    if frozen is not None and frozen in held:
        # Rule 5: not found, and every copy carried a mark this database refuses: it never lands.
        if head.revision == base.revision and current == whole:
            return "confirmed"   # the node as it was: the same request again, its ID, the new mark
        frozen = None            # lost to the restore: merged as after a 412
    if head.revision == base.revision and current == whole:
        return "confirmed"
    if frozen is not None and head.revision > base.revision:
        frozen = None        # asked after a read past its If-Match: it never lands (the give-up rule)
    if frozen is None and latest == current:
        return "adopt"
    if base.request is not None:
        return "review"      # our write, and this lineage does not hold it
    if frozen is not None:
        return "review"      # it may still apply with If-Match base.revision
    if latest == whole:
        return "adopt"
    kept_copy = base.snapshot == base.revision
    body = latest[0] == base.body or current[0] == base.body
    tags = latest[1] == base.tags or current[1] == base.tags
    place = latest[2] == base.place or current[2] == base.place
    if not (body and tags) and base.snapshot:
        if copy is None:
            return ("copy", base.snapshot)
        if copy != "404":
            body = body or copy[0] == base.body
            tags = tags or (kept_copy and copy[1] == base.tags)
    return "merge" if body and tags and place else "review"
