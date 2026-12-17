"""Slice 0h: named specifications of the incoming core. Python 3.10+.

The core is feed_model.py; its bounded exploration is check-feed.py, run by
`make check-models`. These name what incoming.md decides and what the
guide promises (feed-contract.md): an opaque cursor, page order and
catch-up, heads and body freshness, links and the per-source fence,
purges and a read's 404, the lineage checks, our own writes in the feed,
the rebuild and settle, and the scan. The review's five traces (T1 to T5,
`reviews/2026-11-29/output/incoming-traces.txt`) are named here. Each spec
is described in a comment, not a docstring: the mutation runner reads each
test's verbose line whole (traps.md). No server required.
"""

from dataclasses import replace
import unittest

from feed_model import (CURSOR_MAX, NO_LINK, SYNC_BUDGET, UNSHOWN, Base, Body, Client, Head, Item, Own, Page,
                        Refused, sync_resumed, sync_sent,
                        accept_links, accept_listing, accept_node, accept_page, answered, appliable,
                        begin_scan, body_needed, drained, forget, freeze, held_back, link_answered,
                        links_needed, links_sent, node_gone, provisional, rebuild, seen_mark, settle, settled,
                        synced_read)

ZERO = "0" * 64
FIRST = "f" * 64
SECOND = "1" * 64          # its text sorts before FIRST, its seq after
OLD48 = "a" * 48           # the length of a cursor from before slice 9
ODD = "not hex: +/= é"  # any text the server gives is a cursor
A = Head("a", 7, 70, 3, "office")
B = Head("b", 1, 10, 1)
EDGE = ("a", "mentions", "b")


def take(client, after, page, epoch=0, since=frozenset()):
    """Accept PAGE, failing on a rollback; return the client."""
    out, events = accept_page(client, epoch, after, page, since)
    assert ("rollback",) not in events, events
    return out


def rolls_back(result):
    return ("rollback",) in result[1]


class Pages(unittest.TestCase):
    # An empty account: the page's cursor is kept, and the feed is caught up.
    def test_empty_account_finishes_with_the_cursor_it_was_given(self):
        self.assertEqual(take(Client(), None, Page(ZERO, 0)), Client(cursor=ZERO, caught_up=True))

    # I2: the cursor is opaque text; no length or alphabet is checked.
    def test_a_cursor_is_opaque_text_of_any_shape(self):
        for cursor in (FIRST, OLD48, "x", ODD, "1" * CURSOR_MAX):
            try:
                after = take(Client(), None, Page(cursor, 1, (Item(1, "create", "a", 1, Head("a", 1, 10, 1)),)))
            except Refused as refused:
                self.fail(f"{cursor!r} refused: {refused}")
            self.assertEqual(after.cursor, cursor)

    # The store keeps CURSOR_MAX bytes of cursor; more, or none, refuses the page.
    def test_a_cursor_past_the_bound_or_missing_is_refused(self):
        item = (Item(1, "create", "a", 1, Head("a", 1, 10, 1)),)
        for cursor in (None, "", "1" * (CURSOR_MAX + 1), "é" * (CURSOR_MAX // 2 + 1)):
            with self.assertRaises(Refused):
                accept_page(Client(), 0, None, Page(cursor, 1, item))

    # A short page is not the end: only its latest.seq says so.
    def test_short_page_is_not_caught_up_before_latest_seq(self):
        after = take(Client(), None, Page(FIRST, 4, (Item(1, "create", "a", 7, A),)))
        self.assertEqual((after.cursor, after.seq, after.caught_up, body_needed(after)),
                         (FIRST, 1, False, frozenset({"a"})))

    # A page whose last seq reaches its latest.seq is caught up, with no further read.
    def test_a_page_reaching_its_latest_is_caught_up(self):
        after = take(Client(), None, Page(FIRST, 1, (Item(1, "create", "a", 7, A),)))
        self.assertEqual((after.seq, after.caught_up), (1, True))

    # One or two short of latest.seq is not caught up.
    def test_caught_up_only_at_latest(self):
        for latest in (2, 3):
            after = take(Client(), None, Page(FIRST, latest, (Item(1, "create", "a", 7, A),)))
            self.assertFalse(after.caught_up)

    # An empty poll gives the after back; whatever it carries, the stored cursor stays.
    def test_an_empty_poll_keeps_the_stored_cursor(self):
        client = Client(cursor=FIRST, seq=1)
        self.assertEqual(take(client, FIRST, Page(SECOND, 1)), replace(client, caught_up=True))

    # Cursors are never compared as text: a later page may sort earlier.
    def test_cursor_is_not_compared_lexically(self):
        client = Client(cursor=FIRST, seq=1, heads=(A,))
        after = take(client, FIRST, Page(SECOND, 2, (Item(2, "tags", "a", 7, A),)))
        self.assertEqual((after.cursor, after.seq), (SECOND, 2))

    # A gap or disorder refuses the whole page.
    def test_a_gap_or_disorder_refuses_the_whole_page(self):
        one = Item(1, "create", "a", 1, Head("a", 1, 10, 1))
        two = Item(2, "create", "b", 1, Head("b", 1, 20, 1))
        for items in ((two,), (two, one)):
            with self.assertRaisesRegex(Refused, "sequence"):
                accept_page(Client(), 0, None, Page(FIRST, 2, items))

    # A page past its own latest.seq, or empty below it, is refused.
    def test_a_page_above_its_latest_is_refused(self):
        items = (Item(1, "create", "a", 1, Head("a", 1, 10, 1)), Item(2, "create", "b", 1, Head("b", 1, 20, 1)))
        with self.assertRaisesRegex(Refused, "latest"):
            accept_page(Client(), 0, None, Page(FIRST, 1, items))
        with self.assertRaisesRegex(Refused, "latest"):
            accept_page(Client(), 0, None, Page(FIRST, 5))

    # A page asked from a cursor no longer stored changes nothing.
    def test_a_stale_page_after_commit_is_a_noop(self):
        page = Page(FIRST, 1, (Item(1, "create", "a", 7, A),))
        after = take(Client(), None, page)
        self.assertEqual(accept_page(after, 0, None, page), (after, ()))

    # An item's node must be its own, its snapshot within its revision, the node not older.
    def test_an_item_with_a_wrong_node_is_refused(self):
        for item in (Item(1, "update", "a", 1, Head("b", 1, 10, 1)), Item(1, "update", "a", 1, Head("a", 1, 10, 0)),
                     Item(1, "update", "a", 1, Head("a", 1, 10, 2)), Item(1, "update", "a", 3, Head("a", 2, 10, 1))):
            with self.assertRaisesRegex(Refused, "node"):
                accept_page(Client(), 0, None, Page(FIRST, 1, (item,)))

    # A link or unlink item must carry its link member (null is legacy, absent is wrong).
    def test_a_link_item_without_its_link_is_refused(self):
        try:
            accept_page(Client(), 0, None, Page(FIRST, 1, (Item(1, "link", "a", 7, A, NO_LINK),)))
        except Refused as refused:
            self.assertIn("link", str(refused))
        except Exception as other:
            self.fail(f"taken, then {other!r}")
        else:
            self.fail("taken")

    # I7: a page asked in another epoch changes nothing.
    def test_a_page_from_another_epoch_changes_nothing(self):
        client = Client(epoch=2)
        self.assertEqual(accept_page(client, 1, None, Page(FIRST, 1, (Item(1, "create", "a", 7, A),))),
                         (client, ()))


class Heads(unittest.TestCase):
    # The head is the item's node, not the item's own (older) revision.
    def test_changed_head_uses_node_revision_not_event_revision(self):
        client = Client(heads=(Head("a", 2, 20, 1),), bodies=(Body("a", 2, "body"),))
        self.assertEqual(take(client, None, Page(FIRST, 1, (Item(1, "tags", "a", 1, A),))).heads, (A,))

    # A tag change raises the revision, not the snapshot: a body read later is reused.
    def test_tag_only_head_reuses_body_fetched_at_later_revision(self):
        client = Client(bodies=(Body("a", 5, "unchanged"),))
        after = take(client, None, Page(FIRST, 1, (Item(1, "tags", "a", 7, A),)))
        self.assertEqual((after.heads, body_needed(after), after.bodies), ((A,), frozenset(), client.bodies))

    # A snapshot past the body's read needs a read, even from an old item.
    def test_new_snapshot_needs_body_even_when_event_is_old(self):
        client = Client(bodies=(Body("a", 2, "old"),))
        after = take(client, None, Page(FIRST, 1, (Item(1, "update", "a", 1, A),)))
        self.assertEqual(body_needed(after), frozenset({"a"}))

    # An older head never replaces a newer one.
    def test_older_head_does_not_replace_a_newer_observation(self):
        newer = Head("a", 9, 90, 8)
        client = Client(heads=(newer,), bodies=(Body("a", 7, "old"),))
        after = take(client, None, Page(FIRST, 1, (Item(1, "update", "a", 1, A),)))
        self.assertEqual((after.heads, body_needed(after)), ((newer,), frozenset({"a"})))

    # A body read at exactly the snapshot needs no read (the guide: fetch when snapshot is above).
    def test_a_body_read_at_the_snapshot_needs_no_read(self):
        client = Client(heads=(Head("a", 7, 70, 5),), bodies=(Body("a", 5, "current"),))
        self.assertEqual(body_needed(client), frozenset())

    # A body read at exactly the snapshot makes one target with the head.
    def test_a_body_read_at_the_snapshot_is_appliable(self):
        client = Client(heads=(Head("a", 7, 70, 5),), bodies=(Body("a", 5, "current"),))
        self.assertTrue(appliable(client, "a"))
        self.assertFalse(appliable(replace(client, bodies=(Body("a", 4, "old"),)), "a"))

    # A node read is judged against the latest snapshot: an old one leaves the need.
    def test_a_node_read_rechecks_the_latest_snapshot(self):
        client = Client(heads=(A,))
        older, _ = accept_node(client, 0, Head("a", 2, 20), "old")
        newer, _ = accept_node(older, 0, Head("a", 5, 50), "current")
        self.assertEqual((body_needed(older), body_needed(newer), newer.bodies),
                         (frozenset({"a"}), frozenset(), (Body("a", 5, "current"),)))

    # An older read never replaces a newer body.
    def test_an_older_read_does_not_replace_a_newer_body(self):
        client = Client(heads=(A,), bodies=(Body("a", 6, "newer"),))
        after, _ = accept_node(client, 0, Head("a", 5, 50), "older")
        self.assertEqual(after.bodies, (Body("a", 6, "newer"),))

    # T1 (I6): a node read folds its metadata into the head, so no target pairs
    # a revision-5 title with a revision-6 body.
    def test_T1_a_node_read_folds_its_metadata_into_the_head(self):
        client = take(Client(), None, Page(FIRST, 1, (Item(1, "create", "a", 5, Head("a", 5, 50, 5, "t5")),)))
        after, events = accept_node(client, 0, Head("a", 6, 60, 0, "t6"), "body@6")
        self.assertEqual((after.heads, after.bodies, body_needed(after), events),
                         ((Head("a", 6, 60, 5, "t6"),), (Body("a", 6, "body@6"),), frozenset(),
                          (("changed", "a"),)))

    # A node read older than the head held leaves the head alone.
    def test_a_node_read_never_moves_a_head_back(self):
        client = Client(heads=(A,))
        after, events = accept_node(client, 0, Head("a", 4, 40, 0, "older"), "x")
        self.assertEqual((after.heads, events), ((A,), ()))

    # A page gives the snapshot a node read cannot (a read has none).
    def test_a_page_gives_the_snapshot_a_node_read_lacks(self):
        client, _ = accept_node(Client(), 0, Head("a", 7, 70, 0, "office"), "x")
        after = take(client, None, Page(FIRST, 1, (Item(1, "tags", "a", 7, A),)))
        self.assertEqual(after.heads, (A,))

    # An operation the client does not know is "this node changed": a node held takes its newer head,
    # and its body is read once the snapshot is past the body held.
    def test_an_unknown_operation_refreshes_known_node_data(self):
        client = Client(heads=(Head("a", 2, 20, 2),), bodies=(Body("a", 2, "old"),))
        after = take(client, None, Page(FIRST, 1, (Item(1, "future-op", "a", 1, A),)))
        self.assertEqual((after.heads, body_needed(after)), ((A,), frozenset({"a"})))


class Links(unittest.TestCase):
    # Rule 2: link items apply in seq order, whatever revision is held.
    def test_equal_revision_edges_apply_in_sequence_order(self):
        client = Client(heads=(A, B))
        items = (Item(1, "link", "a", 7, A, ("mentions", "b")), Item(2, "unlink", "a", 7, A, ("mentions", "b")),
                 Item(3, "link", "a", 7, A, ("mentions", "b")))
        removed = take(client, None, Page(FIRST, 3, items[:2]))
        after = take(removed, FIRST, Page(SECOND, 3, items[2:]))
        self.assertEqual((removed.edges, after.seq, after.edges), (frozenset(), 3, frozenset({EDGE})))

    # An unlink is never skipped because the revision is held.
    def test_an_unlink_is_not_skipped_by_a_held_revision(self):
        client = Client(heads=(A, B), edges=frozenset({EDGE}))
        item = Item(1, "unlink", "a", 7, A, ("mentions", "b"))
        self.assertEqual(take(client, None, Page(FIRST, 1, (item,))).edges, frozenset())

    # Rule 5: a node first met by an item other than its create owes its links.
    def test_a_node_first_met_by_another_op_owes_its_links(self):
        for op in ("unarchive", "update", "tags"):
            after = take(Client(), None, Page(FIRST, 1, (Item(1, op, "a", 7, A),)))
            self.assertEqual((after.links, links_needed(after)), ((("a", None),), frozenset({"a"})))

    # A node first met by its create owes no links read.
    def test_a_node_first_met_by_its_create_owes_none(self):
        self.assertEqual(take(Client(), None, Page(FIRST, 1, (Item(1, "create", "a", 7, A),))).links, ())

    # A link item from before the feed (link null) owes its source's links.
    def test_a_legacy_null_link_owes_the_source_its_links(self):
        item = Item(1, "unlink", "a", 7, A, None)
        self.assertEqual(take(Client(heads=(A,)), None, Page(FIRST, 1, (item,))).links, (("a", None),))

    # A links answer replaces its source's edges only.
    def test_a_links_answer_replaces_only_its_source(self):
        other = ("b", "related", "a")
        client = links_sent(Client(seq=3, heads=(A, B), links=(("a", None),), edges=frozenset({other})), "a")
        after = accept_links(client, 0, "a", 3, (EDGE,))
        self.assertEqual((after.edges, after.links), (frozenset({other, EDGE}), ()))

    # T2 (I9): a links read is taken while pages keep arriving; the fence is per source.
    def test_T2_a_links_read_is_taken_while_pages_keep_arriving(self):
        client = Client(cursor=FIRST, seq=1, heads=(Head("a", 1, 10, 1),), links=(("a", None),))
        cursors = (FIRST, SECOND, ZERO, "2" * 64)
        for k in range(3):
            client = links_sent(client, "a")
            fence = client.seq
            item = Item(fence + 1, "update", "a", fence + 1, Head("a", fence + 1, 10 * (fence + 1), fence + 1))
            client = take(client, cursors[k], Page(cursors[k + 1], fence + 1, (item,)))
            answered_ = accept_links(client, 0, "a", fence, (EDGE,))
            self.assertEqual((answered_.links, answered_.edges), ((), frozenset({EDGE})))
            client = replace(client, links=(("a", None),))

    # A link or unlink a page brought after the read went out wins over the answer.
    def test_a_page_change_since_the_fence_wins_over_the_answer(self):
        c = ("a", "mentions", "c")
        client = links_sent(Client(cursor=FIRST, seq=3, heads=(A, B), edges=frozenset({EDGE}),
                                   links=(("a", None),)), "a")
        client = take(client, FIRST, Page(SECOND, 5, (Item(4, "unlink", "a", 7, A, ("mentions", "b")),
                                                       Item(5, "link", "a", 7, A, ("mentions", "c")))))
        after = accept_links(client, 0, "a", 3, (EDGE,))
        self.assertEqual((after.edges, after.links, after.touched), (frozenset({c}), (), frozenset()))

    # The answer to a read sent before the last one is ignored; the last one's is taken.
    def test_an_answer_to_an_older_read_is_ignored(self):
        client = links_sent(Client(cursor=FIRST, seq=3, heads=(A, B), links=(("a", None),)), "a")
        client = take(client, FIRST, Page(SECOND, 4, (Item(4, "tags", "a", 7, A),)))
        client = links_sent(client, "a")
        self.assertEqual(accept_links(client, 0, "a", 3, (EDGE,)), client)
        self.assertEqual(accept_links(client, 0, "a", 4, (EDGE,)).edges, frozenset({EDGE}))

    # A new read forgets what pages touched before it went out.
    def test_a_new_read_forgets_what_pages_touched_before_it(self):
        client = links_sent(Client(cursor=FIRST, seq=3, heads=(A, B), links=(("a", None),)), "a")
        client = take(client, FIRST, Page(SECOND, 4, (Item(4, "unlink", "a", 7, A, ("mentions", "b")),)))
        client = links_sent(client, "a")
        self.assertEqual(client.touched, frozenset())
        self.assertEqual(accept_links(client, 0, "a", 4, (EDGE,)).edges, frozenset({EDGE}))

    # A links answer naming another source is refused.
    def test_links_of_another_source_are_refused(self):
        client = links_sent(Client(seq=3, heads=(A, B), links=(("a", None),)), "a")
        with self.assertRaisesRegex(Refused, "source"):
            accept_links(client, 0, "a", 3, (("b", "mentions", "a"),))

    # An edge to a node the feed purged is never taken from a links answer.
    def test_a_links_answer_never_brings_back_an_edge_to_a_purged_node(self):
        client = links_sent(Client(seq=3, heads=(A,), links=(("a", None),), tombs=(("b", "feed"),)), "a")
        self.assertEqual(accept_links(client, 0, "a", 3, (EDGE,)).edges, frozenset())

    # A links answer for a source a read found gone changes nothing.
    def test_a_links_answer_for_a_source_a_read_found_gone_changes_nothing(self):
        client = node_gone(links_sent(Client(seq=3, heads=(A, B), links=(("a", None),)), "a"), 0, "a")
        self.assertEqual(accept_links(client, 0, "a", 3, (EDGE,)), client)

    # I7: a links answer from another epoch changes nothing.
    def test_a_links_answer_from_another_epoch_changes_nothing(self):
        client = links_sent(Client(epoch=1, seq=3, heads=(A, B), links=(("a", None),)), "a")
        self.assertEqual(accept_links(client, 0, "a", 3, (EDGE,)), client)

    # Two sources, both read out: one source's answer keeps what pages touched on the other.
    def test_one_sources_answer_keeps_the_other_sources_touched_edges(self):
        x = Head("x", 1, 30, 1)
        bx = ("b", "m", "x")
        client = Client(cursor="c3", seq=3, caught_up=True, heads=(A, B, x), edges=frozenset({bx}),
                        links=(("a", None), ("b", None)))
        client = links_sent(links_sent(client, "a"), "b")
        client = take(client, "c3", Page("c4", 4, (Item(4, "unlink", "b", 1, B, ("m", "x")),)))
        client = accept_links(client, 0, "a", 3, ())
        client = accept_links(client, 0, "b", 3, (bx,))     # read before the unlink
        self.assertEqual(client.edges, frozenset())

    # A link to a node a read found gone (not yet confirmed) is kept: the 404 may be a proxy's.
    def test_a_link_to_a_node_a_read_found_gone_is_kept(self):
        client = node_gone(Client(cursor=FIRST, seq=1, heads=(A, B)), 0, "b")
        after = take(client, FIRST, Page(SECOND, 2, (Item(2, "link", "a", 7, A, ("mentions", "b")),)))
        self.assertEqual((after.edges, after.tombs), (frozenset({EDGE}), ()))


class Purges(unittest.TestCase):
    # A null node drops every edge to and from it, and its own link payload is not applied.
    def test_a_null_node_drops_every_edge_to_and_from_it(self):
        client = Client(heads=(A, B), bodies=(Body("a", 7, "saved"),), edges=frozenset({EDGE, ("b", "related", "a")}))
        after = take(client, None, Page(FIRST, 1, (Item(1, "link", "a", 1, None, ("mentions", "b")),)))
        self.assertEqual((after.heads, after.bodies, after.edges, after.tombs),
                         ((B,), (), frozenset(), (("a", "feed"),)))

    # A link to a node an earlier item purged is not brought back by an old link item.
    def test_a_purged_target_is_not_brought_back_by_an_old_link(self):
        items = (Item(1, "create", "b", 1, None), Item(2, "link", "a", 7, A, ("mentions", "b")))
        after = take(Client(), None, Page(FIRST, 2, items))
        self.assertEqual((after.tombs, after.edges), ((("b", "feed"),), frozenset()))

    # T5 (I5): a purge retires the body and the links owed, and any read out.
    def test_T5_a_purge_retires_the_body_and_links_owed(self):
        client = links_sent(Client(heads=(Head("a", 1, 10, 1),), links=(("a", None),)), "a")
        client = replace(client, touched=frozenset({EDGE}))
        after = take(client, None, Page(FIRST, 1, (Item(1, "trash", "a", 2, None),)))
        self.assertEqual((body_needed(after), after.links, after.touched, drained(after)),
                         (frozenset(), (), frozenset(), True))

    # A body read answered after the purge cannot bring it back.
    def test_a_body_arriving_after_a_purge_cannot_restore_the_cache(self):
        client = Client(tombs=(("a", "feed"),))
        self.assertEqual(accept_node(client, 0, Head("a", 7, 70), "late"), (client, ()))

    # The per-node machine is told of a purge once.
    def test_a_purge_is_told_to_the_node_machine_once(self):
        items = (Item(1, "update", "a", 2, None), Item(2, "purge", "a", 3, None))
        client, events = accept_page(Client(heads=(A,)), 0, None, Page(FIRST, 2, items))
        self.assertEqual(events, (("purged", "a"),))
        _, again = accept_page(client, 0, FIRST, Page(SECOND, 3, (Item(3, "purge", "a", 3, None),)))
        self.assertEqual(again, ())

    # A purge retires no request of ours on the node: a restore can bring the node back with
    # our write in it, and settle must find it.
    def test_a_purge_keeps_our_requests_on_the_node(self):
        client = freeze(freeze(Client(heads=(A,)), "r1", "a"), "r2", "b")
        after = take(client, None, Page(FIRST, 1, (Item(1, "purge", "a", 8, None),)))
        self.assertEqual(after.own, (Own("r1", "a"), Own("r2", "b")))
        self.assertEqual(rebuild(after, set()).own, (Own("r1", "a"), Own("r2", "b")))

    # A read's 404 never turns a feed tombstone back into a read one.
    def test_a_read_404_never_demotes_a_feed_tombstone(self):
        client = Client(cursor=FIRST, seq=1, tombs=(("a", "feed"),))
        self.assertEqual(node_gone(client, 0, "a").tombs, (("a", "feed"),))

    # A page that is not caught up keeps a read's 404: its purge row may be on a later page.
    def test_a_page_not_caught_up_keeps_a_read_404(self):
        client = node_gone(Client(cursor=FIRST, seq=1, heads=(A, B)), 0, "a")
        after = take(client, FIRST, Page(SECOND, 5, (Item(2, "tags", "b", 2, Head("b", 2, 20, 1)),)))
        self.assertEqual(after.tombs, (("a", "read"),))

    # I3: a read's 404 means purged: reads of it stop until the feed's purge row confirms it.
    def test_a_read_404_stops_reads_until_the_feed_confirms_it(self):
        client = Client(cursor=FIRST, seq=1, caught_up=True, heads=(A,), bodies=(Body("a", 2, "old"),))
        gone = node_gone(replace(client, links=(("a", None),)), 0, "a")
        self.assertEqual((gone.tombs, body_needed(gone), links_needed(gone), gone.caught_up, drained(gone)),
                         ((("a", "read"),), frozenset(), frozenset(), False, False))
        after, events = accept_page(gone, 0, FIRST, Page(SECOND, 2, (Item(2, "purge", "a", 8, None),)))
        self.assertEqual((after.tombs, after.heads, events), ((("a", "feed"),), (), (("purged", "a"),)))

    # A 404 to a read asked in another epoch changes nothing.
    def test_a_read_404_from_another_epoch_changes_nothing(self):
        client = Client(epoch=1, heads=(A,))
        self.assertEqual(node_gone(client, 0, "a"), client)

    # A read's 404 the feed never explains, once caught up, is read again.
    def test_a_read_404_the_feed_never_explains_is_read_again(self):
        client = node_gone(Client(cursor=FIRST, seq=1, heads=(A,)), 0, "a")
        after = take(client, FIRST, Page(FIRST, 1))
        self.assertEqual((after.tombs, body_needed(after)), ((), frozenset({"a"})))

    # A page that shows a node a read found gone lifts the 404 at once.
    def test_a_page_showing_a_read_404_node_alive_lifts_it(self):
        client = node_gone(Client(cursor=FIRST, seq=1, heads=(A,)), 0, "a")
        after = take(client, FIRST, Page(SECOND, 3, (Item(2, "tags", "a", 8, Head("a", 8, 80, 3)),)))
        self.assertEqual(after.tombs, ())

    # A node the feed purged that a page shows again proves a rollback (purged is for good).
    def test_a_node_the_feed_purged_seen_alive_proves_a_rollback(self):
        client = Client(cursor=FIRST, seq=1, tombs=(("a", "feed"),))
        result = accept_page(client, 0, FIRST, Page(SECOND, 2, (Item(2, "update", "a", 9, Head("a", 9, 90, 9)),)))
        self.assertEqual(result, (client, (("rollback",),)))


class Lineage(unittest.TestCase):
    # T3 (I4): a restore reused revision 8; the same revision with another `updated` proves it.
    def test_T3_one_revision_with_two_updated_proves_a_rollback(self):
        client = Client(cursor=FIRST, seq=10, heads=(Head("a", 8, 80, 8),), bodies=(Body("a", 8, "own edit @8"),))
        items = (Item(11, "update", "a", 7, Head("a", 8, 95, 7)), Item(12, "move", "a", 8, Head("a", 8, 95, 7)))
        self.assertEqual(accept_page(client, 0, FIRST, Page(SECOND, 12, items)), (client, (("rollback",),)))

    # A revision our write made, made by another request in the feed, proves a rollback.
    def test_a_revision_our_write_made_made_by_another_proves_a_rollback(self):
        client = Client(cursor=FIRST, seq=1, own=(Own("r8", "a", 8, 80),))
        item = Item(2, "update", "a", 8, Head("a", 9, 90, 9), request=None)
        self.assertTrue(rolls_back(accept_page(client, 0, FIRST, Page(SECOND, 2, (item,)))))

    # Our request carried on another revision than its answer said proves a rollback.
    def test_our_request_on_another_revision_proves_a_rollback(self):
        client = Client(cursor=FIRST, seq=1, own=(Own("r8", "a", 8, 80),))
        item = Item(2, "update", "a", 6, Head("a", 6, 60, 6), request="r8")
        self.assertTrue(rolls_back(accept_page(client, 0, FIRST, Page(SECOND, 2, (item,)))))

    # A link row carries its source's revision: at our write's revision it proves nothing.
    def test_a_link_row_at_our_revision_proves_nothing(self):
        client = Client(cursor=FIRST, seq=1, own=(Own("r8", "a", 8, 80),))
        item = Item(2, "link", "a", 8, Head("a", 8, 80, 8), ("mentions", "b"))
        after, events = accept_page(client, 0, FIRST, Page(SECOND, 3, (item,)))
        self.assertEqual((events, provisional(after)), ((("changed", "a"),), frozenset({"r8"})))

    # An operation the client does not know may make no revision: it proves nothing.
    def test_an_unknown_op_at_our_revision_proves_nothing(self):
        client = Client(cursor=FIRST, seq=1, own=(Own("r8", "a", 8, 80),))
        item = Item(2, "future-op", "a", 8, Head("a", 8, 80, 8))
        self.assertFalse(rolls_back(accept_page(client, 0, FIRST, Page(SECOND, 3, (item,)))))

    # A node read below the revision the server had shown before the read proves a rollback.
    def test_a_node_read_below_its_floor_proves_a_rollback(self):
        client = Client(heads=(A,))
        self.assertTrue(rolls_back(accept_node(client, 0, Head("a", 6, 60), "x", floor=7)))
        self.assertFalse(rolls_back(accept_node(client, 0, Head("a", 7, 70), "x", floor=7)))

    # A node read of a held revision with another `updated` proves a rollback.
    def test_a_node_read_with_two_updated_proves_a_rollback(self):
        self.assertTrue(rolls_back(accept_node(Client(heads=(A,)), 0, Head("a", 7, 71), "x")))

    # A head a node read made (no snapshot known) is held to its fingerprint by a page.
    def test_a_head_a_read_made_is_held_to_its_fingerprint(self):
        client, _ = accept_node(Client(cursor=FIRST, seq=1), 0, Head("a", 7, 70, 0, "office"), "x")
        item = Item(2, "tags", "a", 7, Head("a", 7, 71, 3, "office"))
        self.assertTrue(rolls_back(accept_page(client, 0, FIRST, Page(SECOND, 2, (item,)))))

    # A page whose latest.seq is below the seq already consumed proves a rollback.
    def test_latest_below_our_seq_proves_a_rollback(self):
        client = Client(cursor=FIRST, seq=5)
        try:
            result = accept_page(client, 0, FIRST, Page(FIRST, 3))
        except Refused as refused:
            self.fail(f"refused as malformed: {refused}")
        self.assertEqual(result, (client, (("rollback",),)))

    # An applied answer naming a held revision with another `updated` proves a rollback.
    def test_an_applied_answer_with_two_updated_proves_a_rollback(self):
        client = freeze(Client(heads=(A,)), "r7", "a")
        self.assertTrue(rolls_back(answered(client, 0, "r7", 7, 71)))
        self.assertFalse(rolls_back(answered(client, 0, "r7", 7, 70)))
        self.assertFalse(rolls_back(answered(client, 0, "r7", 7, 0)))     # an answer that showed none


class OwnWrites(unittest.TestCase):
    # D: a page carrying our request confirms our landing; the record goes.
    def test_a_page_carrying_our_request_confirms_its_landing(self):
        client, _ = answered(freeze(Client(cursor=FIRST, seq=1), "r1", "a"), 0, "r1", 2, 20)
        self.assertEqual(provisional(client), frozenset({"r1"}))
        item = Item(2, "update", "a", 2, Head("a", 2, 20, 2), request="r1")
        after, events = accept_page(client, 0, FIRST, Page(SECOND, 2, (item,)), frozenset({"r1"}))
        self.assertEqual((after.own, provisional(after), events[0]),
                         ((), frozenset(), ("landed", "r1", "a", 2, Head("a", 2, 20, 2))))

    # A request whose answer was lost: the page carrying it tells the per-node machine it landed.
    def test_a_page_carrying_an_unanswered_request_tells_its_landing(self):
        client = freeze(Client(cursor=FIRST, seq=1), "r1", "a")
        item = Item(2, "update", "a", 2, Head("a", 3, 30, 3), request="r1")
        _, events = accept_page(client, 0, FIRST, Page(SECOND, 2, (item,)))
        self.assertIn(("landed", "r1", "a", 2, Head("a", 3, 30, 3)), events)

    # A caught-up page asked after our applied answer, not carrying its row: the row is gone.
    def test_a_caught_up_page_asked_after_the_answer_without_the_row_proves_a_rollback(self):
        client, _ = answered(freeze(Client(cursor=FIRST, seq=3), "r1", "a"), 0, "r1", 2, 20)
        self.assertTrue(rolls_back(accept_page(client, 0, FIRST, Page(FIRST, 3), frozenset({"r1"}))))

    # A page asked before the answer came may predate our write: it proves nothing.
    def test_a_caught_up_page_asked_before_the_answer_proves_nothing(self):
        client, _ = answered(freeze(Client(cursor=FIRST, seq=3), "r1", "a"), 0, "r1", 2, 20)
        after = take(client, FIRST, Page(FIRST, 3))
        self.assertEqual(provisional(after), frozenset({"r1"}))

    # A page that is not caught up may hold the row on a later page: it proves nothing yet.
    def test_a_page_not_caught_up_proves_nothing_yet(self):
        client, _ = answered(freeze(Client(cursor=FIRST, seq=3), "r1", "a"), 0, "r1", 2, 20)
        item = Item(4, "tags", "b", 2, Head("b", 2, 20, 1))
        self.assertFalse(rolls_back(accept_page(client, 0, FIRST, Page(SECOND, 6, (item,)), frozenset({"r1"}))))

    # An applied answer to a request sent before a rebuild: no provisional landing; settle again.
    def test_an_answer_from_before_a_rebuild_is_settled_again(self):
        client = rebuild(freeze(Client(), "r1", "a"), set())
        after, events = answered(client, 0, "r1", 2, 20)
        self.assertEqual((provisional(after), after.settle, events), (frozenset(), frozenset({"a"}), ()))

    # An applied answer asks for a poll: its row is to be seen.
    def test_an_applied_answer_asks_for_a_poll(self):
        client, _ = answered(freeze(Client(caught_up=True), "r1", "a"), 0, "r1", 2, 20)
        self.assertFalse(client.caught_up)

    # Until a page carries our landing, no target is built for that node.
    def test_a_target_waits_until_a_page_carries_our_landing(self):
        client = freeze(Client(cursor=FIRST, seq=1, heads=(Head("a", 2, 20, 2),), bodies=(Body("a", 2, "mine"),)),
                        "r1", "a")
        client, _ = answered(client, 0, "r1", 2, 20)
        self.assertFalse(appliable(client, "a"))
        item = Item(2, "update", "a", 2, Head("a", 2, 20, 2), request="r1")
        self.assertTrue(appliable(take(client, FIRST, Page(SECOND, 2, (item,)), since=frozenset({"r1"})), "a"))

    # No target is built for a node being settled, or one a 404 or the feed says is gone.
    def test_a_target_waits_while_its_node_is_settled_or_gone(self):
        client = Client(heads=(A,), bodies=(Body("a", 7, "x"),))
        self.assertTrue(appliable(client, "a"))
        for blocked in (replace(client, settle=frozenset({"a"})), replace(client, tombs=(("a", "read"),))):
            self.assertFalse(appliable(blocked, "a"))

    # A link row carrying our link request is its landing; the head still moves.
    def test_a_link_row_carrying_our_request_is_its_landing(self):
        client = freeze(Client(cursor=FIRST, seq=1, heads=(Head("a", 2, 20, 2),)), "k1", "a", link=True)
        item = Item(2, "link", "a", 3, Head("a", 3, 30, 3), ("mentions", "b"), "k1")
        after, events = accept_page(client, 0, FIRST, Page(SECOND, 2, (item,)))
        self.assertEqual((after.own, after.heads, events[0]),
                         ((), (Head("a", 3, 30, 3),), ("landed", "k1", "a", 3, Head("a", 3, 30, 3))))

    # A row carrying our write's request updates the head like any item.
    def test_a_row_carrying_our_request_updates_the_head(self):
        client, _ = answered(freeze(Client(cursor=FIRST, seq=1, heads=(Head("a", 1, 10, 1),)), "r1", "a"),
                             0, "r1", 2, 20)
        item = Item(2, "update", "a", 2, Head("a", 3, 30, 3), request="r1")
        after = take(client, FIRST, Page(SECOND, 2, (item,)), since=frozenset({"r1"}))
        self.assertEqual(after.heads, (Head("a", 3, 30, 3),))

    # A landing retires its own request only, never another of ours on the node.
    def test_a_landing_retires_only_its_own_request(self):
        client = freeze(freeze(Client(cursor=FIRST, seq=1), "r1", "a"), "r2", "a")
        item = Item(2, "update", "a", 2, Head("a", 2, 20, 2), request="r1")
        self.assertEqual(take(client, FIRST, Page(SECOND, 2, (item,))).own, (Own("r2", "a"),))

    # A page judges only the landings answered before it was asked.
    def test_a_page_judges_only_the_landings_answered_before_it(self):
        client = freeze(freeze(Client(cursor=FIRST, seq=1), "r1", "a"), "r2", "b")
        client, _ = answered(client, 0, "r1", 2, 20)
        client, _ = answered(client, 0, "r2", 2, 21)
        item = Item(2, "update", "a", 2, Head("a", 2, 20, 2), request="r1")
        after = take(client, FIRST, Page(SECOND, 2, (item,)), since=frozenset({"r1"}))
        self.assertEqual(provisional(after), frozenset({"r2"}))

    # A request of ours whose answer has not come does not hold the target (0c's machine
    # holds a node with a request out; a given-up ID with no successor must not hold it for ever).
    def test_an_unanswered_request_does_not_hold_the_target(self):
        client = freeze(Client(heads=(A,), bodies=(Body("a", 7, "x"),)), "r1", "a")
        self.assertTrue(appliable(client, "a"))

    # A link's answer names no revision: never a provisional landing. A PUT's 200 (it was there)
    # and a DELETE's 404 (none was) keep no ID: retired at once. A 201 or 204 waits for its row.
    def test_a_link_answer_retires_or_waits_never_lands(self):
        client = freeze(Client(), "k1", "a", link=True)
        self.assertEqual(answered(client, 0, "k1", 3, 30), (client, ()))
        for status, own in ((200, ()), (404, ()), (201, (Own("k1", "a", link=True),)),
                            (204, (Own("k1", "a", link=True),))):
            self.assertEqual(link_answered(client, "k1", status).own, own)
        self.assertEqual(link_answered(freeze(Client(), "r1", "a"), "r1", 200).own, (Own("r1", "a"),))

    # Without the echo (0c's flag clear) no row will carry our request: no provisional landing,
    # and nothing waits for one.
    def test_without_the_echo_no_landing_is_provisional(self):
        client, events = answered(freeze(Client(), "r1", "a"), 0, "r1", 2, 20, echoes=False)
        self.assertEqual((client.own, provisional(client), events), ((), frozenset(), ()))

    # Freeze records a request once; forget drops it.
    def test_freeze_records_once_and_forget_drops(self):
        client = freeze(freeze(Client(), "r1", "a"), "r1", "a")
        self.assertEqual((client.own, forget(client, "r1").own), ((Own("r1", "a"),), ()))


class Rebuilds(unittest.TestCase):
    # T4 (I7): after a rebuild, a node read asked in the old epoch is not taken.
    def test_T4_after_a_rebuild_an_old_epoch_read_is_ignored(self):
        client = rebuild(Client(cursor=FIRST, seq=4, heads=(A,), tombs=(("b", "feed"),)), set())
        after, events = accept_node(client, 0, Head("b", 9, 90), "late old-epoch body")
        self.assertEqual((after, events), (client, ()))

    # I1: a rebuild drops the remote cache and every obligation, keeps our requests
    # with what their answers said forgotten, and settles each node with a base.
    def test_a_rebuild_drops_the_cache_and_keeps_our_requests(self):
        client = links_sent(Client(epoch=3, cursor=FIRST, seq=4, caught_up=True, heads=(A, B),
                                   bodies=(Body("a", 7, "x"),), edges=frozenset({EDGE}), links=(("b", None),),
                                   tombs=(("c", "feed"),), own=(Own("r1", "a", 8, 80),)), "b")
        self.assertEqual(rebuild(client, {"a"}), Client(epoch=4, own=(Own("r1", "a"),), settle=frozenset({"a"})))

    # After a rebuild, a node the old epoch saw purged can be there again (a restore predating it).
    def test_after_a_rebuild_a_node_purged_before_can_come_back(self):
        client = rebuild(Client(cursor=FIRST, seq=4, tombs=(("a", "feed"),)), set())
        after = take(client, None, Page(SECOND, 1, (Item(1, "create", "a", 1, Head("a", 1, 10, 1)),)), epoch=1)
        self.assertEqual(after.heads, (Head("a", 1, 10, 1),))

    # Settled, a node leaves the settle set.
    def test_settled_leaves_the_settle_set(self):
        self.assertEqual(settled(Client(settle=frozenset({"a", "b"})), "a").settle, frozenset({"b"}))


HOME = "home"     # a base's place (kind, state, parent) where a test does not move it


def base(revision=2, updated=20, snapshot=2, body="A", tags="t", place=HOME, request=None):
    return Base(revision, updated, snapshot, body, tags, place, request)


def ask(mine, head, current, found, copy, latest, frozen, kept=(), held=frozenset()):
    """settle, with (body, tags) pairs given the base's place, and each
    lookup answer asked at HEAD unless given as (revision, head when asked)."""
    if current is not None and len(current) == 2:
        current += (HOME,)
    if len(latest) == 2:
        latest += (HOME,)
    at = head.revision if head else 0
    found = {k: (v if isinstance(v, tuple) else (v, at)) for k, v in found.items()}
    return settle(mine, head, current, found, copy, latest, frozen, kept, held)


class Settle(unittest.TestCase):
    # I1: the head still at the base's (revision, updated): carry on, a frozen request resent as
    # it is. A new cursor format's 410 ends here for every node a peer left alone: no review.
    def test_settle_a_matching_fingerprint_confirms_with_no_read(self):
        self.assertEqual(ask(base(), Head("a", 2, 20, 2, "t"), ("A", "t"), {}, None, ("L", "t"), "r1"), "confirmed")

    # A node the new lineage does not hold is dead (H1 decides what follows).
    def test_settle_a_node_not_in_this_lineage_is_dead(self):
        self.assertEqual(ask(base(), None, None, {}, None, ("L", "t"), None), "dead")

    # The lookup is asked, after the read, for the frozen request and the base's own write.
    def test_settle_asks_the_lookup_for_each_request_after_the_read(self):
        head = Head("a", 3, 30, 3, "t")
        self.assertEqual(ask(base(request="r0"), head, ("P", "t"), {}, None, ("L", "t"), "r1"), ("lookup", "r1"))
        self.assertEqual(ask(base(request="r0"), head, ("P", "t"), {"r1": None}, None, ("L", "t"), "r1"),
                         ("lookup", "r0"))

    # S2 (settle_order): a lookup that found nothing counts only for the head read before it.
    # The frozen request's own copy can land after it; once the head moved, ask again.
    def test_settle_asks_again_once_the_head_moved_past_its_lookup(self):
        head = Head("a", 3, 30, 3, "t")
        self.assertEqual(ask(base(), head, ("L1", "t"), {"F": (None, 2)}, ("A", "t"), ("L2", "t"), "F"),
                         ("lookup", "F"))
        self.assertEqual(ask(base(), head, ("L1", "t"), {"F": (3, 3)}, ("A", "t"), ("L2", "t"), "F"),
                         ("landed", "F", 3))

    # Our frozen request found in this lineage: the per-node machine recovers it, at the
    # revision the lookup names (not the head's).
    def test_settle_our_frozen_request_found_is_landed(self):
        self.assertEqual(ask(base(), Head("a", 4, 40, 4, "t"), ("P", "t"), {"r1": 3}, None, ("L", "t"), "r1"),
                         ("landed", "r1", 3))

    # Every request ID the node keeps is asked (given up, or kept on a Dead node), and the
    # newest of ours that landed is recovered.
    def test_settle_looks_up_every_kept_request_and_lands_the_newest(self):
        head = Head("a", 4, 40, 4, "t")
        self.assertEqual(ask(base(), head, ("P", "t"), {}, None, ("L", "t"), None, ("r0", "r1")), ("lookup", "r0"))
        self.assertEqual(ask(base(), head, ("P", "t"), {"r0": 2, "r1": 3}, None, ("L", "t"), None, ("r0", "r1")),
                         ("landed", "r1", 3))
        self.assertEqual(ask(base(request="r1"), head, ("P", "t"), {"r1": 2, "r2": 3}, None, ("L", "t"), None,
                             ("r2",)), ("landed", "r2", 3))

    # The base our own write made, found at its revision: the base stands.
    def test_settle_our_base_write_found_confirms(self):
        self.assertEqual(ask(base(request="r0"), Head("a", 4, 40, 4, "t"), ("P", "t"), {"r0": 2}, None,
                             ("L", "t"), None), "confirmed")

    # The base our own write made, not in this lineage: our content is unsent again: review,
    # unless the head already holds the save.
    def test_settle_our_base_write_lost_reviews(self):
        head = Head("a", 2, 25, 2, "t")
        self.assertEqual(ask(base(body="L", request="r0"), head, ("P", "t"), {"r0": None}, None, ("L", "t"), None),
                         "review")
        self.assertEqual(ask(base(body="L", request="r0"), Head("a", 3, 30, 3, "t"), ("L", "t"), {"r0": None}, None,
                             ("L", "t"), None), "adopt")

    # A frozen request the head is past never lands here (the give-up rule): retired into a merge.
    def test_settle_a_frozen_request_the_head_is_past_is_retired(self):
        self.assertEqual(ask(base(), Head("a", 3, 30, 1, "T"), ("A", "T"), {"r1": None}, None, ("L", "t"), "r1"),
                         "merge")

    # A frozen request the head is not past may still apply with the old If-Match: review.
    def test_settle_a_frozen_request_the_head_is_not_past_reviews(self):
        for head in (Head("a", 2, 25, 2, "t"), Head("a", 1, 10, 1, "t")):
            self.assertEqual(ask(base(), head, ("P", "t"), {"r1": None}, None, ("L", "t"), "r1"), "review")

    # Below the base's revision, a frozen request may land later on another's work:
    # review, even when the head holds the save.
    def test_settle_a_frozen_request_above_the_head_reviews_though_the_head_holds_the_save(self):
        self.assertEqual(ask(base(), Head("a", 1, 15, 1, "t"), ("L", "t"), {"r1": None}, None, ("L", "t"), "r1"),
                         "review")

    # Nothing local beyond a base that was not ours: take the head (the guide's rule 7).
    def test_settle_nothing_local_adopts(self):
        self.assertEqual(ask(base(), Head("a", 2, 25, 2, "t"), ("P", "t"), {}, None, ("A", "t"), None), "adopt")

    # The head already holds the latest save: take it.
    def test_settle_the_head_holding_the_save_adopts(self):
        self.assertEqual(ask(base(), Head("a", 4, 40, 4, "t"), ("L", "t"), {}, None, ("L", "t"), None), "adopt")

    # A field the save did not change needs no proof: the head's value wins it in any merge.
    def test_settle_a_field_the_save_did_not_change_needs_no_proof(self):
        self.assertEqual(ask(base(), Head("a", 4, 40, 2, "T"), ("A", "T"), {}, None, ("L", "t"), None), "merge")
        self.assertEqual(ask(base(), Head("a", 4, 40, 4, "t"), ("P", "t"), {}, None, ("A", "u"), None), "merge")

    # A changed field proven by the copy of the base's content revision: merge.
    def test_settle_a_changed_field_proven_by_the_copy_merges(self):
        head = Head("a", 4, 40, 4, "T")
        self.assertEqual(ask(base(), head, ("P", "T"), {}, None, ("L", "t"), None), ("copy", 2))
        self.assertEqual(ask(base(), head, ("P", "T"), {}, ("A", "t"), ("L", "t"), None), "merge")

    # A changed field nothing proves: review. A place no copy keeps is proven by the head alone.
    def test_settle_a_changed_field_nothing_proves_reviews(self):
        head = Head("a", 4, 40, 4, "T")
        self.assertEqual(ask(base(), head, ("P", "T"), {}, ("Q", "t"), ("L", "t"), None), "review")
        self.assertEqual(ask(base(), head, ("P", "T"), {}, "404", ("L", "t"), None), "review")
        self.assertEqual(ask(base(snapshot=0), head, ("P", "T"), {}, None, ("L", "t"), None), "review")
        self.assertEqual(ask(base(), head, ("A", "t", "R"), {}, None, ("A", "t", "Q"), None), "review")

    # A base revision that kept no copy reads the copy of its body's revision.
    def test_settle_reads_the_copy_of_the_base_body_revision(self):
        mine = base(revision=3, snapshot=2, tags="T3")
        self.assertEqual(ask(mine, Head("a", 5, 50, 5, "T3"), ("P", "T3"), {}, None, ("L", "T3"), None), ("copy", 2))

    # A base revision that kept no copy (a tag change): its tags are proven only by the head's.
    def test_settle_tags_of_a_metadata_revision_are_proven_by_the_head(self):
        mine = base(revision=3, snapshot=2, tags="T3")
        self.assertEqual(ask(mine, Head("a", 5, 50, 5, "T3"), ("P", "T3"), {}, ("A", "t"), ("A", "u"), None), "merge")
        self.assertEqual(ask(mine, Head("a", 5, 50, 5, "T5"), ("P", "T5"), {}, ("A", "T3"), ("A", "u"), None),
                         "review")

    # The head at the base's revision with the base's every field (another `updated`): the base stands.
    def test_settle_the_same_revision_with_the_base_content_confirms(self):
        self.assertEqual(ask(base(), Head("a", 2, 25, 2, "t"), ("A", "t"), {"r1": None}, None, ("L", "t"), "r1"),
                         "confirmed")

    # S1: the same revision, body and tags, but another place (a restored lineage reached the
    # revision by a move where ours was an archive): not confirmed; a frozen request reviews.
    def test_settle_the_same_revision_in_another_place_is_not_confirmed(self):
        head = Head("a", 2, 25, 2, "t")
        self.assertEqual(ask(base(), head, ("A", "t", "moved"), {"r1": None}, None, ("L", "t"), "r1"), "review")
        self.assertEqual(ask(base(), head, ("A", "t", "moved"), {}, None, ("L", "t"), None), "merge")


class Scan(unittest.TestCase):
    # Scan-plus-replay: the replay starts at the cursor /latest gave before the first list page.
    def test_a_scan_starts_from_latest_read_before_it(self):
        self.assertEqual(begin_scan(Client(epoch=1), 1, FIRST, 9), Client(epoch=1, cursor=FIRST, seq=9))
        self.assertEqual(begin_scan(Client(epoch=1, cursor=FIRST, seq=9), 1, SECOND, 12),
                         Client(epoch=1, cursor=FIRST, seq=9))

    # I8: every listed node, active, archived or trashed, owes its body and its links.
    def test_every_listed_node_owes_its_body_and_links(self):
        client, _ = accept_listing(Client(), 0, (A, B))
        self.assertEqual((body_needed(client), links_needed(client)), (frozenset({"a", "b"}), frozenset({"a", "b"})))

    # A listing asked in another epoch, of a purged node, or older than the head held, changes nothing.
    def test_a_listing_never_brings_back_or_moves_back(self):
        self.assertEqual(accept_listing(Client(epoch=1), 0, (A,)), (Client(epoch=1), ()))
        gone = Client(tombs=(("a", "feed"),))
        self.assertEqual(accept_listing(gone, 0, (A,))[0].heads, ())
        newer = Head("a", 9, 90, 9)
        self.assertEqual(accept_listing(Client(heads=(newer,)), 0, (A,))[0].heads, (newer,))

    # A listed node of a held revision with another `updated` proves a rollback.
    def test_a_listed_node_with_two_updated_proves_a_rollback(self):
        self.assertTrue(rolls_back(accept_listing(Client(heads=(A,)), 0, (Head("a", 7, 71, 3),))))


class RestoreMark(unittest.TestCase):
    # M1r2 (restore-mark.md). Rule 4: an answer that shows no mark is not covered: taken as before.
    def test_an_answer_with_no_mark_is_taken_as_before(self):
        client = Client(mark=0)
        self.assertEqual(seen_mark(client, None), (client, "take"))

    # Rule 2: the first mark an answer shows is not taken from it: a sync is due; its own read decides.
    def test_the_first_mark_is_confirmed_by_the_syncs_read(self):
        self.assertEqual(seen_mark(Client(), 3), (Client(suspect=3), "sync"))
        self.assertEqual(synced_read(Client(suspect=3), 3), (Client(), "first"))
        self.assertEqual(synced_read(Client(suspect=0), 1), (Client(left=frozenset({0})), "first"))

    # Rule 3: another mark brings a sync: its read decides whether the database was restored.
    def test_another_mark_is_a_restore_only_if_the_syncs_read_shows_it(self):
        self.assertEqual(seen_mark(Client(mark=0), 1), (Client(mark=0, suspect=1), "sync"))
        self.assertEqual(seen_mark(Client(mark=0), 0)[1], "take")
        # The mark synced to before is left at once (`leave`); the rebuild takes the new one.
        self.assertEqual(synced_read(Client(mark=0, suspect=1), 1), (Client(mark=0, left=frozenset({0})), "restored"))
        self.assertEqual(synced_read(Client(mark=1, suspect=0), 1), (Client(mark=1, left=frozenset({0})), "late"))

    # The M1r2 review, round 2: the core's mark functions have the client and the answer's mark as their only
    # parameters. A check of names, not of what a body reads (round 3, S3-2).
    def test_marks_are_judged_from_the_answer_alone(self):
        import ast
        from pathlib import Path
        tree = ast.parse((Path(__file__).resolve().parent / "feed_model.py").read_text())
        found = {f.name: [a.arg for a in f.args.args] for f in ast.walk(tree) if isinstance(f, ast.FunctionDef)}
        self.assertEqual((found["seen_mark"], found["synced_read"]), (["client", "mark"], ["client", "mark"]))
        self.assertFalse([f for f, a in found.items() if "now" in a])

    # The round-2 review's case: the database's mark now first, then a late answer of the replaced one.
    # It is not a restore to its mark: the read shows the mark synced to, and every answer after is taken.
    def test_a_late_answer_after_the_first_mark_does_not_wedge(self):
        c, verdict = seen_mark(Client(), 1)
        c, verdict = synced_read(c, 1)
        c = replace(c, mark=1)                      # the rebuild under it
        c, verdict = seen_mark(c, 0)
        self.assertEqual(verdict, "sync")
        c, verdict = synced_read(c, 1)
        self.assertEqual((verdict, c.mark, c.left), ("late", 1, frozenset({0})))
        self.assertEqual([seen_mark(c, 1)[1] for _ in range(3)], ["take"] * 3)

    # Rule 4: a mark synced away from is late, from the database a restore replaced: it settles nothing.
    def test_a_mark_synced_away_from_is_dropped(self):
        self.assertEqual(seen_mark(Client(mark=1, left=frozenset({0})), 0)[1], "drop")

    # Rule 3: the sync is the 410's rebuild: a new epoch, under the new mark, the old one left. A 410
    # with no new mark (a hand swap, a new cursor format) keeps the mark.
    def test_a_rebuild_takes_the_new_mark_and_leaves_the_old(self):
        after = rebuild(Client(epoch=2, mark=0), {"a"}, 1)
        self.assertEqual((after.epoch, after.mark, after.left, after.settle), (3, 1, frozenset({0}), frozenset({"a"})))
        same = rebuild(Client(epoch=2, mark=0), {"a"})
        self.assertEqual((same.mark, same.left), (0, frozenset()))

    # Rule 5: held back are the requests every copy of which carried a mark this database refuses;
    # one sent with no mark can still land, so it is never held.
    def test_held_back_are_the_requests_sent_with_a_mark_left(self):
        client = Client(mark=1, left=frozenset({0}))
        self.assertEqual(held_back(client, (("r1", 0), ("r2", 1), ("r3", None))), frozenset({"r1"}))

    # Rule 5: a held frozen request is looked up before anything, even with the fingerprint matching.
    def test_settle_a_held_request_asks_the_lookup_first(self):
        held = frozenset({"r1"})
        self.assertEqual(ask(base(), Head("a", 2, 20, 2, "t"), ("A", "t"), {}, None, ("L", "t"), "r1", held=held),
                         ("lookup", "r1"))

    # Rule 5: not found, the node as it was: the same request again (confirmed, its ID, the new mark).
    def test_settle_a_held_request_not_found_on_the_node_as_it_was_is_sent_again(self):
        held = frozenset({"r1"})
        self.assertEqual(ask(base(), Head("a", 2, 21, 2, "t"), ("A", "t"), {"r1": None}, None, ("L", "t"), "r1",
                             held=held), "confirmed")

    # Rule 5: not found and the node not as it was, even at the same revision: it never lands; as after
    # a 412: a merge where the base is proven (here by its copy), else a review. Not held (a hand swap's
    # 410, its mark kept), it may still apply with that If-Match: a review.
    # Round 3 (S3-3): a proxy strips Techo-Mark from a 412 restored to our live write, which carried the mark
    # synced to: a sign of a restore with no mark to read. A sync falls due; its read decides. To a write
    # that carried an older mark, it is dropped: the restore's own settle settles it.
    def test_a_restored_refusal_with_no_mark_brings_a_sync(self):
        world = self.world_module()
        w = world["world"](world["Left"]())
        l = w.local._replace(frozen="r1", expected=1, sent=("L", "t", "home", 0))
        w = w._replace(local=l)
        m = world["Msg"]("put!", w.session, w.client.epoch, ("r1", 1, "L", "t", 0), ("restored",), None)
        after = world["put_answer"](w, m)
        self.assertEqual((after.client, after.local), (replace(w.client, suspect=UNSHOWN), w.local))
        older = world["put_answer"](w, m._replace(key=("r1", 1, "L", "t", None)))
        self.assertEqual(older.client, w.client)

    # The M1r2 review, round 3 (S1-A): while a sync is due no answer settles anything. Our write lands after
    # the backup; its 200 is delayed; the restore refuses the resent copy and a sync falls due; the 200, still
    # showing the mark synced to, is set aside. The sync's read shows the restore: the client starts again,
    # settles a, and the write is looked up and sent again; nothing lands blind, a ends clean.
    def test_a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due(self):
        world = self.world_module()
        w = world["world"](world["Left"](edits=1, crashes=1, backups=1, restores=1))
        w = self.go(world, w, "backup", "edit", "put", "serve put", "crash", "resend", "restore", "serve put")
        late = next(m for m in w.wire if m.kind == "put!" and m.body[0] == "200")
        refusal = next(m for m in w.wire if m.kind == "put!" and m.body[0] == "restored")
        w = world["deliver"](w._replace(wire=tuple(m for m in w.wire if m != refusal)), refusal)
        self.assertEqual(w.client.suspect, 1)
        before = w
        w = world["deliver"](w._replace(wire=tuple(m for m in w.wire if m != late)), late)
        self.assertEqual((w.client, w.local), (before.client, before.local))
        end = world["drain"](w, {})
        x = world["node_of"](end.server, "a")
        self.assertEqual((end.local.end, end.local.base.revision, x.content, end.client.mark),
                         ("", x.revision, "L", 1))

    # Round 3 (S2-C): a sync whose read shows no mark goes again within its budget, then stalls for the person.
    def test_a_sync_whose_read_shows_no_mark_stalls_after_its_budget(self):
        c = Client(mark=0, suspect=1)
        for n in range(SYNC_BUDGET):
            c, go = sync_sent(c)
            self.assertEqual((go, c.sync_sends), (True, n + 1))
            self.assertEqual(synced_read(c, None), (c, "none"))
        c, go = sync_sent(c)
        self.assertEqual((go, c.sync_stalled, c.suspect), (False, True, 1))
        self.assertEqual(sync_resumed(c), Client(mark=0, suspect=1))
        self.assertEqual(synced_read(c, 1), (Client(mark=0, left=frozenset({0})), "restored"))

    # Round 3 (S3-3): every mark stripped after one was learnt: the feed does not start again without end.
    # The restored refusal brings a sync whose read shows none; the sync stalls, and the drain ends there.
    def test_a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end(self):
        world = self.world_module()
        w = world["world"](world["Left"](edits=1, backups=1, restores=1))._replace(strips="all")
        w = self.go(world, w, "backup", "edit", "restore", "put", "serve put", "deliver put!")
        self.assertEqual(w.client.suspect, UNSHOWN)
        end = world["drain"](w, {})
        self.assertEqual((end.client.sync_stalled, end.client.epoch, end.local.frozen), (True, w.client.epoch, "r1"))

    def world_module(self):
        from pathlib import Path
        from runpy import run_path
        return run_path(str(Path(__file__).resolve().parent / "check-feed.py"))

    def go(self, world, w, *labels):
        for label in labels:
            found = [v for lab, v in world["moves"](w) if lab == label]
            self.assertEqual(len(found), 1, f"{label}: {[lab for lab, _ in world['moves'](w)]}")
            world["check"](w, label, found[0])
            w = found[0]
        return w

    # Rule 5 (M1r2 review, S2-3): a kept request held back and not found never lands: settle forgets it, so
    # the client's own requests list only ones that may land.
    def test_settle_forgets_a_held_kept_request(self):
        from pathlib import Path
        from runpy import run_path
        world = run_path(str(Path(__file__).resolve().parent / "check-feed.py"))
        w = world["world"](world["Left"]())
        h = Head("a", 1, 1, 1, ("t", "home"))
        c = replace(w.client, mark=1, left=frozenset({0}), own=(Own("r1", "a"),), settle=frozenset({"a"}),
                    heads=(h,) + w.client.heads[1:])
        l = w.local._replace(kept=(("r1", ("A2", "t", "home", 0), 1),))
        after = world["apply_settle"](w._replace(client=c, local=l), "adopt")
        self.assertEqual((after.client.own, after.local.kept), ((), ()))

    def test_settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore(self):
        head = Head("a", 2, 25, 2, "t")
        self.assertEqual(ask(base(), head, ("P", "t"), {"r1": None}, ("A", "t"), ("L", "t"), "r1"), "review")
        self.assertEqual(ask(base(), head, ("P", "t"), {"r1": None}, ("A", "t"), ("L", "t"), "r1",
                             held=frozenset({"r1"})), "merge")
        self.assertEqual(ask(base(), Head("a", 3, 30, 3, "t"), ("A", "T"), {"r1": None}, ("A", "t"), ("L", "t"),
                             "r1", held=frozenset({"r1"})), "merge")
        self.assertEqual(ask(base(), Head("a", 2, 25, 2, "t"), ("A", "t"), {"r1": None}, None, ("A", "t"),
                             "r1", held=frozenset({"r1"})), "confirmed")

    # Rule 5: found, the backup held it: landed, never called lost.
    def test_settle_a_held_request_found_is_landed(self):
        self.assertEqual(ask(base(), Head("a", 3, 30, 3, "t"), ("L", "t"), {"r1": 3}, None, ("L", "t"), "r1",
                             held=frozenset({"r1"})), ("landed", "r1", 3))


class Drain(unittest.TestCase):
    # Drained means every obligation is clear.
    def test_drained_needs_every_obligation_clear(self):
        clear = Client(caught_up=True, heads=(A,), bodies=(Body("a", 7, "x"),))
        self.assertTrue(drained(clear))
        for blocked in (replace(clear, caught_up=False), replace(clear, bodies=(Body("a", 2, "x"),)),
                        replace(clear, links=(("a", None),)), replace(clear, tombs=(("b", "read"),)),
                        replace(clear, settle=frozenset({"a"})), replace(clear, own=(Own("r1", "a", 8, 80),))):
            self.assertFalse(drained(blocked))
        self.assertTrue(drained(replace(clear, own=(Own("r1", "a"),))))


if __name__ == "__main__":
    unittest.main()
