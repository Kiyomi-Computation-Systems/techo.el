"""Does the upload exploration ever reach a reconcile whose base is wrong?

Oracle: if the server history holds revision attempt.expected + 1 with the
attempt's content (what GET /revisions/{n} would show), our write landed and
that revision is the true merge base. Compare the pure merge from the
machine's base with the merge from the true base, over every reached state.
Run once with the model's own peer values, once adding a peer revert.
"""
import sys
from collections import deque
from dataclasses import replace
from pathlib import Path
from runpy import run_path

PLANS = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(PLANS))
from tag_model import Content, reconcile, server_tags  # noqa: E402

U = run_path(str(PLANS / "check-note-upload.py"))
Version, edges = U["Version"], U["edges"]


def with_revert(w):
    yield from edges(w)
    if not w.peer_wrote:  # one extra peer action: restore the original content
        head = w.history[-1]
        yield "peer revert", replace(w, history=w.history + (Version(head.revision + 1, "original", ("work",)),),
                                     peer_wrote=True)


def explore(gen, depth):
    start = U["World"]()
    seen, queue, wrong, reconciles = {start}, deque([(start, 0)]), [], 0
    while queue:
        w, level = queue.popleft()
        if level == depth:
            continue
        for event, v in gen(w):
            c = v.client
            if c.phase == "reconciling" and w.client.phase != "reconciling":
                reconciles += 1
                a = c.attempt
                landed = [h for h in v.history if h.revision == a.expected + 1
                          and h.text == a.text and h.tags == server_tags(a.tags, c.base.tags)]
                if landed:
                    t = landed[0]
                    local, remote = Content(c.local, c.tags), Content(c.conflict.text, c.conflict.tags)
                    got = reconcile(Content(c.base.text, c.base.tags), local, remote)
                    want = reconcile(Content(t.text, t.tags), local, remote)
                    if got != want:
                        wrong.append((v.history, (a.text, a.tags), got, want))
            if v not in seen:
                seen.add(v)
                queue.append((v, level + 1))
    return len(seen), reconciles, wrong


for label, gen in (("model peer values", edges), ("plus peer revert", with_revert)):
    states, reconciles, wrong = explore(gen, 9)
    print(f"{label}: {states:,} states, {reconciles:,} reconcile entries, {len(wrong)} with a wrong merge")
    for h, a, got, want in wrong[:2]:
        print("   history", h, "\n   attempt", a, "machine merge", got, "true-base merge", want)
