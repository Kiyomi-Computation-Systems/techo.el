"""Concrete traces against the unmutated feed_model.py (scratch copy)."""
from dataclasses import replace
import importlib.util
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


m = load(HERE / "feed_model.py", "feed_model")
Body, Client, Head, Item, Page = m.Body, m.Client, m.Head, m.Item, m.Page
C1, C2, C3, C4 = "1" * 48, "2" * 48, "3" * 48, "4" * 48

print("T1 GET metadata is never folded into heads: composite of old head + newer body")
c = m.accept_page(Client(), None, Page(C1, 1, (Item(1, "create", "a", 5, Head("a", 5, 5, ("t5",))),)))
# Server then writes rev 6 (title/tags/body change, snapshot 6); the client's GET answers rev 6.
c = m.accept_body(c, Body("a", 6, "body@6"))
print("  heads", c.heads, "bodies", c.bodies, "body_needed", set(c.body_needed))

print("T2 links refresh starves while pages keep arriving (conservative fence)")
c = Client(cursor=C1, seq=1, heads=(Head("a", 1, 1),), links_needed=frozenset({"a"}))
cursors = [C1, C2, C3, C4]
for k in range(3):
    req = c.seq
    c = m.accept_page(c, cursors[k], Page(cursors[k + 1], c.seq + 1, (Item(c.seq + 1, "update", "a", c.seq + 1, Head("a", c.seq + 1, c.seq + 1)),)))
    c2 = m.accept_links(c, "a", req, (("a", "mentions", "b"),))
    print(f"  refresh requested at seq {req}, answered after page to seq {c.seq}: accepted={c2 is not c}, links_needed={set(c2.links_needed)}")

print("T3 undetected restore + revision reuse: stale body and stale head kept silently")
c = Client(cursor=C1, seq=10, heads=(Head("a", 8, 8),), bodies=(Body("a", 8, "client's own edit @8"),))
# Restore to a backup where a is at rev 6; another device writes rev 7 (body) and rev 8 (move).
c = m.accept_page(c, C1, Page(C2, 12, (Item(11, "update", "a", 7, Head("a", 8, 7)), Item(12, "move", "a", 8, Head("a", 8, 7)))))
print("  heads", c.heads, "bodies", c.bodies, "body_needed", set(c.body_needed))

print("T4 after 410 rebuild, an old-epoch body callback is accepted into the new epoch")
c = Client(cursor=C1, seq=4, heads=(Head("a", 7, 7),), purged=frozenset({"b"}))
r = m.rebuild(c)
r2 = m.accept_body(r, Body("b", 9, "late old-epoch body of a node purged in old epoch"))
print("  new-epoch bodies", r2.bodies, "epoch", r2.epoch)

print("T5 purged node: obligations retired only by code no test checks")
c = Client(heads=(Head("a", 1, 1),), body_needed=frozenset({"a"}), links_needed=frozenset({"a"}))
c = m.accept_page(c, None, Page(C1, 1, (Item(1, "trash", "a", 2, None),)))
print("  body_needed", set(c.body_needed), "links_needed", set(c.links_needed))
