"""Named slice-8 contract checks. Python 3.10+; no server required."""
from dataclasses import replace
import unittest

from feed_model import Body, Client, Head, Item, Page, accept_body, accept_links, accept_page, rebuild


ZERO = "0" * 48
FIRST = "f" * 48
SECOND = "1" * 48  # Cursor text order deliberately disagrees with seq order.
A = Head("a", 7, 3, ("office",))
B = Head("b", 1, 1)
EDGE = ("a", "mentions", "b")


class FeedContractTests(unittest.TestCase):
    def test_empty_account_finishes_with_string_cursor(self):
        self.assertEqual(accept_page(Client(), None, Page(ZERO, 0)),
                         Client(cursor=ZERO, caught_up=True))

    def test_short_page_is_not_caught_up_before_latest_seq(self):
        page = Page(FIRST, 4, (Item(1, "create", "a", 1, A),))
        after = accept_page(Client(), None, page)
        self.assertEqual((after.cursor, after.seq, after.caught_up, after.body_needed),
                         (FIRST, 1, False, frozenset({"a"})))

    def test_full_page_can_finish_without_a_target_cursor(self):
        page = Page(FIRST, 1, (Item(1, "create", "a", 1, A),))
        after = accept_page(Client(), None, page)
        self.assertEqual((after.seq, after.caught_up, after.body_needed),
                         (1, True, frozenset({"a"})))

    def test_empty_poll_keeps_the_resume_cursor(self):
        client = Client(cursor=FIRST, seq=1)
        self.assertEqual(accept_page(client, FIRST, Page(FIRST, 1)),
                         replace(client, caught_up=True))

    def test_cursor_is_not_compared_lexically(self):
        client = Client(cursor=FIRST, seq=1, heads=(A,))
        after = accept_page(client, FIRST, Page(SECOND, 2, (Item(2, "tags", "a", 7, A),)))
        self.assertEqual((after.cursor, after.seq), (SECOND, 2))

    def test_changed_head_uses_node_revision_not_event_revision(self):
        client = Client(heads=(Head("a", 2, 1),), bodies=(Body("a", 2, "body"),))
        after = accept_page(client, None, Page(FIRST, 1, (Item(1, "tags", "a", 1, A),)))
        self.assertEqual(after.heads, (A,))

    def test_tag_only_head_reuses_body_fetched_at_later_revision(self):
        client = Client(bodies=(Body("a", 5, "unchanged"),))
        after = accept_page(client, None, Page(FIRST, 1, (Item(1, "tags", "a", 7, A),)))
        self.assertEqual((after.heads, after.body_needed, after.bodies),
                         ((A,), frozenset(), client.bodies))

    def test_new_snapshot_needs_body_even_when_event_is_old(self):
        client = Client(bodies=(Body("a", 2, "old"),))
        after = accept_page(client, None, Page(FIRST, 1, (Item(1, "update", "a", 1, A),)))
        self.assertEqual(after.body_needed, frozenset({"a"}))

    def test_older_head_does_not_replace_a_newer_observation(self):
        newer = Head("a", 9, 8)
        client = Client(heads=(newer,), bodies=(Body("a", 7, "old"),))
        after = accept_page(client, None, Page(FIRST, 1, (Item(1, "update", "a", 1, A),)))
        self.assertEqual((after.heads, after.body_needed), ((newer,), frozenset({"a"})))

    def test_equal_revision_edges_apply_in_sequence_order(self):
        client = Client(heads=(A, B))
        items = (Item(1, "link", "a", 7, A, ("mentions", "b")),
                 Item(2, "unlink", "a", 7, A, ("mentions", "b")),
                 Item(3, "link", "a", 7, A, ("mentions", "b")))
        removed = accept_page(client, None, Page(FIRST, 3, items[:2]))
        after = accept_page(removed, FIRST, Page(SECOND, 3, items[2:]))
        self.assertEqual((removed.edges, after.seq, after.edges),
                         (frozenset(), 3, frozenset({EDGE})))

    def test_unlink_is_not_skipped_by_held_revision(self):
        client = Client(heads=(A, B), edges=frozenset({EDGE}))
        item = Item(1, "unlink", "a", 7, A, ("mentions", "b"))
        self.assertEqual(accept_page(client, None, Page(FIRST, 1, (item,))).edges, frozenset())

    def test_null_node_on_old_link_drops_all_incident_edges(self):
        client = Client(heads=(A, B), bodies=(Body("a", 7, "saved"),),
                        edges=frozenset({EDGE, ("b", "related", "a")}),
                        local=(("a", "unsent edit"),))
        item = Item(1, "link", "a", 1, None, ("mentions", "b"))
        after = accept_page(client, None, Page(FIRST, 1, (item,)))
        self.assertEqual((after.heads, after.bodies, after.edges, after.purged, after.local),
                         ((B,), (), frozenset(), frozenset({"a"}), client.local))

    def test_known_purged_target_is_not_reintroduced_by_old_link(self):
        items = (Item(1, "create", "b", 1, None),
                 Item(2, "link", "a", 7, A, ("mentions", "b")))
        after = accept_page(Client(), None, Page(FIRST, 2, items))
        self.assertEqual((after.purged, after.edges), (frozenset({"b"}), frozenset()))

    def test_first_noncreate_observation_requires_out_links(self):
        item = Item(1, "unarchive", "a", 7, A)
        self.assertEqual(accept_page(Client(), None, Page(FIRST, 1, (item,))).links_needed,
                         frozenset({"a"}))

    def test_legacy_null_link_requires_out_links(self):
        item = Item(1, "unlink", "a", 7, A, None)
        self.assertEqual(accept_page(Client(heads=(A,)), None, Page(FIRST, 1, (item,))).links_needed,
                         frozenset({"a"}))

    def test_unknown_operation_refreshes_known_node_data(self):
        item = Item(1, "future-op", "a", 1, A)
        after = accept_page(Client(), None, Page(FIRST, 1, (item,)))
        self.assertEqual((after.heads, after.body_needed), ((A,), frozenset({"a"})))

    def test_body_response_rechecks_latest_snapshot(self):
        client = Client(heads=(A,), body_needed=frozenset({"a"}))
        older = accept_body(client, Body("a", 2, "old"))
        newer = accept_body(older, Body("a", 5, "current"))
        self.assertEqual((older.body_needed, newer.body_needed, newer.bodies),
                         (frozenset({"a"}), frozenset(), (Body("a", 5, "current"),)))

    def test_body_arriving_after_purge_cannot_restore_remote_cache(self):
        client = Client(purged=frozenset({"a"}))
        self.assertEqual(accept_body(client, Body("a", 7, "late")), client)

    def test_links_refresh_replaces_only_its_source(self):
        other = ("b", "related", "a")
        client = Client(seq=3, heads=(A, B), links_needed=frozenset({"a"}),
                        edges=frozenset({other}))
        after = accept_links(client, "a", 3, (EDGE,))
        self.assertEqual((after.edges, after.links_needed), (frozenset({other, EDGE}), frozenset()))

    def test_links_refresh_cannot_overwrite_a_later_page(self):
        client = Client(seq=3, heads=(A,), links_needed=frozenset({"a"}))
        item = Item(4, "unlink", "a", 7, A, ("mentions", "b"))
        after = accept_page(client, None, Page(FIRST, 4, (item,)))
        self.assertEqual(accept_links(after, "a", 3, (EDGE,)), after)
        self.assertEqual(after.seq, 4)

    def test_stale_page_after_commit_is_a_noop(self):
        page = Page(FIRST, 1, (Item(1, "create", "a", 1, A),))
        after = accept_page(Client(), None, page)
        self.assertEqual(accept_page(after, None, page), after)
        self.assertEqual(after.seq, 1)

    def test_receipt_before_checkpoint_can_be_lost_then_replayed(self):
        before = Client()
        page = Page(FIRST, 1, (Item(1, "create", "a", 1, A),))
        staged = accept_page(before, None, page)
        # Only the returned immutable state is the abstract committed value.
        self.assertEqual((before.cursor, before.body_needed), (None, frozenset()))
        self.assertEqual(accept_page(before, None, page), staged)
        self.assertEqual(staged.body_needed, frozenset({"a"}))

    def test_sequence_gap_rejects_whole_page(self):
        page = Page(FIRST, 2, (Item(2, "create", "a", 1, A),))
        with self.assertRaisesRegex(ValueError, "sequence"):
            accept_page(Client(), None, page)

    def test_signaled_restore_rebuild_quarantines_unsent_work(self):
        client = Client(cursor=FIRST, seq=4, heads=(A,), bodies=(Body("a", 7, "old"),),
                        edges=frozenset({EDGE}), local=(("a", "new draft"),), outbox=("frozen PUT",))
        after = rebuild(client)
        self.assertEqual((after.cursor, after.seq, after.heads, after.bodies, after.edges,
                          after.local, after.outbox, after.quarantine, after.epoch),
                         (None, 0, (), (), frozenset(), client.local, (),
                          ((client.heads, client.bodies, client.outbox),), 1))


if __name__ == "__main__":
    unittest.main()
