"""Pure tag protocol model, not a production Unicode normalizer.

Names are symbolic canonical atoms except for the explicit normalization
fixtures. Client previews and the server oracle are separate. Server Future
and 日本 model words the client cannot fold (tags.md, "Proven, refused,
unproven"): the server stores Server Future as server-future and 日本 as
itself, and the client knows neither until a stored tag shows it. None
means an omitted property; () means a known empty set.
"""

from dataclasses import dataclass

UNVERIFIED = "unverified-normalization"
UNPROVABLE = ("Server Future", "日本")


def preview(raw, known=()):
    """The stored forms of RAW where the client can prove every one, else
    UNVERIFIED. A word equal to a stored tag in KNOWN is proven: Techo
    stores a stored tag as itself."""
    if raw is None:
        return None
    names = []
    for name in raw:
        if name in known:
            names.append(name)
        elif name in UNPROVABLE:
            return UNVERIFIED
        else:
            names.append({"Work Space": "work-space", "WORK": "work"}.get(name, name))
    return tuple(sorted(set(names)))


def server_tags(raw, previous=()):
    if raw is None:
        return previous
    oracle = {"Work Space": "work-space", "WORK": "work",
              "Server Future": "server-future"}
    return tuple(sorted({oracle.get(name, name) for name in raw}))


def same_raw(a, b):
    """Raw tag lists are sets: reordering or repeating a name is not an edit."""
    if a is None or b is None:
        return a is b
    return set(a) == set(b)


def effective_tags(raw, base, correspondence=None, known=()):
    """The stored forms of the local RAW tags, as far as the client can prove
    them: the base's for an omitted property, an acknowledged spelling's,
    or the preview's, which takes the base's stored tags and KNOWN as proof."""
    if raw is None:
        return base
    if correspondence is not None and same_raw(raw, correspondence[0]):
        return correspondence[1]
    return preview(raw, tuple(base or ()) + tuple(known))


@dataclass(frozen=True)
class Review:
    reason: str


@dataclass(frozen=True)
class Content:
    text: str
    tags: tuple | None


def merge_tags(base, local, remote):
    """Inputs are known canonical sets; oversized unions require review."""
    b, l, r = set(base), set(local), set(remote)
    result = tuple(sorted((b & l & r) | (l - b) | (r - b)))
    return Review("tag-cap") if len(result) > 50 else result


def reconcile(base, local, remote, correspondence=None, known=()):
    """Three Content values; local tags may be omitted or unproven. KNOWN
    holds stored tags from elsewhere in the account. A review only where it
    can matter: an unproven local word decides the result only when the
    remote removed a base name, which that word might be stored as."""
    if local.text == base.text:
        text = remote.text
    elif remote.text == base.text or local.text == remote.text:
        text = local.text
    else:
        return Review("prose")
    if local.tags is None:
        return Content(text, remote.tags)  # omitted: the PUT omits them, and the server keeps its own
    tags = effective_tags(local.tags, base.tags, correspondence, tuple(remote.tags) + tuple(known))
    if base.tags is None or tags == UNVERIFIED and not set(base.tags) <= set(remote.tags):
        return Review("normalization")
    if tags == UNVERIFIED:
        # Every base name is still on the remote, so each local word stays
        # whatever it is stored as: a proven word goes as its stored form,
        # once; an unproven one raw; with the remote's additions. The server
        # counts entries as sent, so the cap counts this list. (A word proven
        # by equality to a stored tag is its own stored form already.)
        stored = [preview((word,)) for word in local.tags]
        words = {word if s == UNVERIFIED else s[0] for word, s in zip(local.tags, stored)}
        sent = tuple(sorted(words | (set(remote.tags) - set(base.tags))))
        return Review("tag-cap") if len(sent) > 50 else Content(text, sent)
    merged = merge_tags(base.tags, tags, remote.tags)
    if isinstance(merged, Review):
        return merged
    return Content(text, merged)
