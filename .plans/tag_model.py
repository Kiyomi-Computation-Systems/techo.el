"""Pure tag protocol model, not a production Unicode normalizer.

Names are symbolic canonical atoms except for the explicit normalization
fixtures. Client previews and the server oracle are separate. Server Future
models a spelling whose equivalence the client cannot establish on recovery.
None means an omitted property; () means a known empty set.
"""

from dataclasses import dataclass

UNVERIFIED = "unverified-normalization"


def preview(raw):
    if raw is None:
        return None
    names = []
    for name in raw:
        if name == "Server Future":
            return UNVERIFIED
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


def effective_tags(raw, base, correspondence=None):
    if raw is None:
        return base
    if correspondence is not None and same_raw(raw, correspondence[0]):
        return correspondence[1]
    return preview(raw)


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


def reconcile(base, local, remote, correspondence=None):
    """Three Content values; local tags may be omitted or unverifiable."""
    if local.text == base.text:
        text = remote.text
    elif remote.text == base.text or local.text == remote.text:
        text = local.text
    else:
        return Review("prose")
    tags = effective_tags(local.tags, base.tags, correspondence)
    if tags == UNVERIFIED or base.tags is None:
        return Review("normalization")
    merged = merge_tags(base.tags, tags, remote.tags)
    if isinstance(merged, Review):
        return merged
    return Content(text, merged)
