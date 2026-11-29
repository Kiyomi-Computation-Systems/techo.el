"""Pure observation-cache model for Techo slice 8; not a production worker."""
from dataclasses import dataclass, replace


@dataclass(frozen=True)
class Head:
    id: str
    revision: int
    snapshot: int
    tags: tuple = ()


@dataclass(frozen=True)
class Body:
    id: str
    answer_revision: int
    text: str


@dataclass(frozen=True)
class Item:
    seq: int
    op: str
    id: str
    revision: int
    node: Head | None
    link: tuple | None = None


@dataclass(frozen=True)
class Page:
    cursor: str
    latest_seq: int
    items: tuple = ()


@dataclass(frozen=True)
class Client:
    cursor: str | None = None
    seq: int = 0
    caught_up: bool = False
    heads: tuple = ()
    bodies: tuple = ()
    edges: frozenset = frozenset()
    body_needed: frozenset = frozenset()
    links_needed: frozenset = frozenset()
    purged: frozenset = frozenset()
    local: tuple = ()
    outbox: tuple = ()
    quarantine: tuple = ()
    epoch: int = 0


def accept_page(client, after, page):
    if after != client.cursor:
        return client
    if (not isinstance(page.cursor, str) or len(page.cursor) != 48
            or any(c not in "0123456789abcdef" for c in page.cursor)):
        raise ValueError("cursor shape")
    sequences = tuple(item.seq for item in page.items)
    if sequences != tuple(range(client.seq + 1, client.seq + 1 + len(sequences))):
        raise ValueError("sequence gap or disorder")
    seq = sequences[-1] if sequences else client.seq
    if seq > page.latest_seq or (not sequences and seq != page.latest_seq):
        raise ValueError("sequence/latest mismatch")
    if not sequences and client.cursor is not None and page.cursor != after:
        raise ValueError("empty page changed resume cursor")

    heads = {head.id: head for head in client.heads}
    bodies = {body.id: body for body in client.bodies}
    edges = set(client.edges)
    body_needed = set(client.body_needed)
    links_needed = set(client.links_needed)
    purged = set(client.purged)
    for item in page.items:
        if item.node is None:
            heads.pop(item.id, None)
            bodies.pop(item.id, None)
            edges = {edge for edge in edges if item.id not in (edge[0], edge[2])}
            body_needed.discard(item.id)
            links_needed.discard(item.id)
            purged.add(item.id)
            continue
        if item.node.id != item.id or not 0 < item.node.snapshot <= item.node.revision:
            raise ValueError("node identity or snapshot")
        if item.id in purged:
            raise ValueError("purged identity reappeared without rebuild")
        if item.id not in heads and item.op != "create":
            links_needed.add(item.id)
        old = heads.get(item.id)
        if old is None or item.node.revision > old.revision:
            heads[item.id] = item.node
        head = heads[item.id]
        body = bodies.get(item.id)
        if body is None or head.snapshot > body.answer_revision:
            body_needed.add(item.id)
        else:
            body_needed.discard(item.id)
        # Edge events remain ordered even when their source head is already held.
        if item.op in ("link", "unlink"):
            if item.link is None:
                links_needed.add(item.id)
            else:
                kind, target = item.link
                edge = (item.id, kind, target)
                if item.op == "link" and target not in purged:
                    edges.add(edge)
                else:
                    edges.discard(edge)
    return replace(client, cursor=page.cursor, seq=seq,
                   caught_up=not page.items or seq >= page.latest_seq,
                   heads=tuple(heads[k] for k in sorted(heads)),
                   bodies=tuple(bodies[k] for k in sorted(bodies)),
                   edges=frozenset(edges), body_needed=frozenset(body_needed),
                   links_needed=frozenset(links_needed), purged=frozenset(purged))


def accept_body(client, body):
    if body.id in client.purged:
        return client
    bodies = {cached.id: cached for cached in client.bodies}
    if body.id in bodies and bodies[body.id].answer_revision > body.answer_revision:
        return client
    bodies[body.id] = body
    heads = {head.id: head for head in client.heads}
    needed = set(client.body_needed)
    if body.id in heads and heads[body.id].snapshot > body.answer_revision:
        needed.add(body.id)
    else:
        needed.discard(body.id)
    return replace(client, bodies=tuple(bodies[k] for k in sorted(bodies)),
                   body_needed=frozenset(needed))


def accept_links(client, source, requested_seq, edges):
    # Conservative model fence: any accepted page forces this refresh to retry.
    if requested_seq != client.seq or source in client.purged:
        return client
    if any(edge[0] != source for edge in edges):
        raise ValueError("wrong source in links response")
    current = {edge for edge in client.edges if edge[0] != source}
    current.update(edge for edge in edges if edge[2] not in client.purged)
    return replace(client, edges=frozenset(current), links_needed=client.links_needed - {source})


def rebuild(client):
    # Remote cache reset never grants permission to erase Org files or resend PUTs.
    recovery = (client.heads, client.bodies, client.outbox)
    return Client(local=client.local, quarantine=client.quarantine + (recovery,),
                  epoch=client.epoch + 1)
