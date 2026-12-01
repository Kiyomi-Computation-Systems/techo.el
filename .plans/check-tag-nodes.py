"""Named tag and outgoing protocol specifications; run directly with Python 3.10+."""

from dataclasses import replace
from pathlib import Path
from runpy import run_path
import unittest
from tag_model import UNVERIFIED, Content, Review, merge_tags, preview, reconcile

HERE = Path(__file__).resolve().parent
CREATE = run_path(str(HERE / "check-note-create.py"))
UPLOAD = run_path(str(HERE / "check-note-upload.py"))
INCOMING = run_path(str(HERE / "check-incoming.py"))
BOOTSTRAP = run_path(str(HERE / "check-bootstrap.py"))


class NodeTagTests(unittest.TestCase):
    def test_incoming_tag_only_change_requires_property_write(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2")
        target = dict(INCOMING["edges"](state)).get("write 0")
        actual = target.disk[0] if target else "no-property-write"
        self.assertEqual(actual, Content("node-0", ("office",)))

    def test_incoming_ack_carries_tags_without_own_snapshot(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2", "write 0", "ack 0")
        self.assertEqual((state.base[0].revision, state.base[0].snapshot,
                          state.base[0].content, state.inbox[0]),
                         (2, 1, Content("node-0", ("office",)), 0))

    def test_incoming_prepared_target_keeps_agreed_base_pinned(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2")
        self.assertEqual((state.base[0].content, state.base[0].revision,
                          state.intent[0].content, state.intent[0].revision),
                         (Content("node-0", ("work",)), 1, Content("node-0", ("office",)), 2))

    def test_incoming_written_file_does_not_ack_base_early(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2", "write 0")
        self.assertEqual((state.disk[0].tags, state.base[0].content.tags,
                          state.base[0].revision, state.inbox[0], state.intent[0].revision),
                         (("office",), ("work",), 1, 2, 2))

    def test_incoming_restart_preserves_tag_target(self):
        state = INCOMING["trace"]("page 1", "prepare 0@2", "write 0", "restart")
        target = state.intent[0]
        actual = target.content.tags if target else "no-target"
        self.assertEqual((actual, state.ready[0], state.disk[0].tags),
                         (("office",), False, ("office",)))

    def test_incoming_saved_tag_divergence_keeps_review_inputs(self):
        state = INCOMING["trace"]("edit 0", "save tags", "page 1")
        reviewed = dict(INCOMING["edges"](state)).get("review 0@2")
        remote = reviewed.review_nodes[0] if reviewed else None
        actual = remote.content.tags if remote else "no-remote"
        self.assertEqual((state.disk[0].tags, state.base[0].revision, actual),
                         (("local",), 1, ("office",)))

    def test_bootstrap_fetches_current_tags_not_snapshot(self):
        client = BOOTSTRAP["Client"](phase="live", cursor=4, fence=4, needed=(1, 2, 0, 1))
        state = BOOTSTRAP["State"](client=client, seq=4)
        after = BOOTSTRAP["fetch_body"](state, 1)
        head = after.copies[1]
        self.assertEqual((head.revision, head.snapshot, head.body, head.tags, after.cursor),
                         (2, 1, "one", ("office",), 4))

    def test_bootstrap_tag_download_survives_staged_restart(self):
        client = BOOTSTRAP["Client"](phase="live", cursor=4, fence=4, needed=(1, 2, 0, 1))
        state = BOOTSTRAP["State"](client=client, seq=4)
        for action in ("body 1", "crash", "body 1", "commit"):
            state = BOOTSTRAP["step"](state, action)
        self.assertEqual((state.client.copies[1].tags, state.client.cursor), (("office",), 4))

    def test_bootstrap_uncommitted_tag_target_is_discarded(self):
        client = BOOTSTRAP["Client"](phase="live", cursor=4, fence=4, needed=(1, 2, 0, 1))
        state = BOOTSTRAP["State"](client=client, seq=4)
        prepared = BOOTSTRAP["step"](state, "body 1")
        after = dict(BOOTSTRAP["edges"](prepared))["crash"]
        self.assertEqual((prepared.staged.copies[1].tags, after.client.copies[1]),
                         (("office",), BOOTSTRAP["ABSENT"]))


    def accepted_upload(self, tags=("Server Future",)):
        client, request = UPLOAD["Client"](tags=tags).issue("put")
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        return client.receive(reply)[0]

    def test_upload_tag_only_save_is_pending(self):
        client = replace(UPLOAD["Client"](), tags=())
        self.assertEqual(client.state, "pending")

    def test_upload_recovery_checks_tags(self):
        attempt = UPLOAD["Attempt"](1, "A", 7, ("home",))
        client = UPLOAD["Client"](local="A", tags=("home",), attempt=attempt,
                                  phase="checking", token=1, unresolved=True)
        remote = UPLOAD["Version"](8, "A", ("office",))
        after, _ = client.receive(UPLOAD["Message"]("read", 1, remote))
        self.assertEqual((after.base, after.attempt), (UPLOAD["INITIAL"], attempt))

    def test_upload_omitted_tags_are_preserved(self):
        head = UPLOAD["Version"](7, "original", ("work",))
        attempt = UPLOAD["Attempt"](1, "A", 7, None)
        history, _ = UPLOAD["serve"]((head,), UPLOAD["Message"]("put", 1, attempt))
        self.assertEqual(history[-1].tags, ("work",))

    def test_create_response_normalizes_tags(self):
        payload = CREATE["Payload"](tags=("Work Space",))
        msg = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], payload)
        server, _ = CREATE["Server"]().handle(msg)
        self.assertEqual(server.node.payload.tags, ("work-space",))

    def test_create_response_tags_are_sorted_and_distinct(self):
        payload = CREATE["Payload"](tags=("work", "Work Space", "WORK", "office"))
        msg = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], payload)
        _, reply = CREATE["Server"]().handle(msg)
        self.assertEqual(reply.data.payload.tags, ("office", "work", "work-space"))

    def test_preview_compares_sets(self):
        self.assertEqual(preview(("work-space", "WORK", "work")), ("work", "work-space"))

    def test_preview_unknown_is_unverified(self):
        self.assertEqual(preview(("Server Future",)), UNVERIFIED)

    def test_preview_is_unverified_wherever_the_unprovable_name_sits(self):
        for raw in (("Server Future", "work"), ("work", "Server Future"),
                    ("work", "Server Future", "office")):
            with self.subTest(raw=raw):
                self.assertEqual(preview(raw), UNVERIFIED)

    def test_preview_keeps_omitted_apart_from_empty(self):
        self.assertIsNone(preview(None))
        self.assertEqual(preview(()), ())

    def test_create_omitted_tags_default_empty(self):
        payload = CREATE["Payload"](tags=None)
        request = CREATE["Message"]("create", 1, CREATE["NOTE_ID"], payload)
        server, _ = CREATE["Server"]().handle(request)
        self.assertEqual(server.node.payload.tags, ())

    def test_create_tag_save_updates_local_content(self):
        world = CREATE["trace"]("capture", "tags home")
        self.assertEqual(world.client.local.tags, ("Work Space",))

    def test_upload_tag_save_keeps_frozen_attempt(self):
        world = UPLOAD["trace"]("save A", "dispatch", "tags clear")
        self.assertEqual((world.client.tags, world.client.attempt.tags), ((), ("work",)))

    def test_upload_clean_includes_tag_agreement(self):
        world = UPLOAD["trace"]("tags home")
        self.assertEqual(world.client.state, "pending")

    def test_create_tag_only_collision_requires_review(self):
        remote = CREATE["Node"](CREATE["Payload"](tags=("office",)), 3)
        first = CREATE["Node"](CREATE["Payload"](tags=("office",)))
        world = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                server=CREATE["Server"](node=remote, older=(first,)))
        self.assertEqual((world.client.phase, world.client.result), ("review", Review("identity")))

    def test_create_normalized_recovery_establishes(self):
        world = CREATE["trace"]("capture", "tags home", "connect", "dispatch", "serve 1", "drop 1",
                                "restart/timeout", "dispatch", "serve 2", "deliver 2")
        self.assertEqual((world.client.phase, world.client.base.payload.tags, world.client.tag_ack),
                         ("established", ("work-space",), (("Work Space",), ("work-space",))))

    def test_create_unknown_recovery_requires_review(self):
        world = CREATE["trace"]("capture", "tags future", "connect", "dispatch", "serve 1", "drop 1",
                                "restart/timeout", "dispatch", "serve 2", "deliver 2", "dispatch", "serve 3",
                                "deliver 3", server=CREATE["Server"](modern=False))
        self.assertEqual((world.client.phase, world.client.detail, world.client.result),
                         ("review", world.server.node, Review("identity")))

    def test_create_success_is_authoritative(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        tags = after.base.payload.tags if after.base else "no-base"
        self.assertEqual((after.phase, tags), ("established", ("server-future",)))

    def test_create_retry_freezes_original_tags(self):
        payload = CREATE["Payload"](tags=("work",))
        client, _ = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("office",)), live=None)
        _, retry = client.issue()
        self.assertEqual(retry.data.tags, ("work",))

    def test_create_handoff_keeps_later_tag_edit_pending(self):
        payload = CREATE["Payload"](tags=("work",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("office",)))
        _, reply = CREATE["Server"]().handle(request)
        world = CREATE["upload_handoff"](client.receive(reply))
        self.assertEqual((world.client.state, world.client.tags, world.client.base.tags),
                         ("pending", ("office",), ("work",)))

    def test_create_handoff_carries_normalization_ack(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        world = CREATE["upload_handoff"](client.receive(reply))
        self.assertEqual((world.client.state, world.client.tags, world.client.base.tags),
                         ("clean", ("Server Future",), ("server-future",)))

    def test_create_canonical_tags_need_no_correspondence(self):
        payload = CREATE["Payload"](tags=("work",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        self.assertEqual((after.phase, after.base, after.tag_ack), ("established", reply.data, None))

    def test_upload_retry_freezes_tags_and_preview(self):
        client, first = UPLOAD["Client"](tags=("Work Space",)).issue("put")
        client = client.save_tags(("office",))
        _, retry = client.issue("put")
        self.assertEqual((retry.data, retry.data.canonical), (first.data, ("work-space",)))

    def test_upload_ack_keeps_newer_tag_edit_pending(self):
        client, request = UPLOAD["Client"](tags=("Work Space",)).issue("put")
        client = client.save_tags(("office",))
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        after, _ = client.receive(reply)
        self.assertEqual((after.tags, after.base.tags, after.state, after.tag_ack),
                         (("office",), ("work-space",), "pending", None))

    def test_upload_lost_reply_keeps_newer_clear_pending(self):
        world = UPLOAD["trace"]("tags home", "dispatch", "serve 1", "drop 1",
                                "tags clear", "recover", "serve 2", "deliver 2", "dispatch")
        self.assertEqual((world.client.base.tags, world.client.attempt.tags,
                          world.client.attempt.expected), (("work-space",), (), 8))

    def test_upload_success_normalization_has_no_echo(self):
        after = self.accepted_upload()
        self.assertEqual((after.state, after.tags, after.base.tags),
                         ("clean", ("Server Future",), ("server-future",)))

    def test_upload_canonical_tags_need_no_correspondence(self):
        after = self.accepted_upload(("work",))
        self.assertEqual((after.state, after.base.revision, after.tag_ack), ("clean", 8, None))

    def test_upload_restart_retains_normalization_ack(self):
        after = replace(self.accepted_upload(), token=20)
        self.assertEqual((after.state, after.tag_ack),
                         ("clean", (("Server Future",), ("server-future",))))

    def test_saving_same_raw_tags_preserves_ack(self):
        after = self.accepted_upload().save_tags(("Server Future",))
        self.assertEqual(after.state, "clean")

    def test_saving_new_raw_tags_retires_ack(self):
        after = self.accepted_upload().save_tags(("office",))
        self.assertEqual((after.state, after.tag_ack), ("pending", None))

    def test_upload_old_correspondence_cannot_mask_new_tags(self):
        client = replace(self.accepted_upload(), tags=("office",))
        self.assertEqual(client.state, "pending")

    def test_canonical_write_requires_current_generation(self):
        after = self.accepted_upload().save("B").canonical_write(0)
        self.assertEqual((after.local, after.tags), ("B", ("Server Future",)))

    def test_canonical_write_requires_unchanged_raw_tags(self):
        after = replace(self.accepted_upload(), tags=("office",)).canonical_write(0)
        self.assertEqual(after.tags, ("office",))

    def test_canonical_write_finishes_without_upload(self):
        after = self.accepted_upload().canonical_write(0)
        self.assertEqual((after.tags, after.tag_ack, after.state),
                         (("server-future",), None, "clean"))

    def test_upload_explicit_empty_clears_tags(self):
        after = self.accepted_upload(())
        self.assertEqual((after.base.tags, after.state), ((), "clean"))

    def test_upload_freezes_omitted_field_presence(self):
        client, request = UPLOAD["Client"](tags=None, local="A").issue("put")
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        after, _ = client.receive(reply)
        self.assertEqual((request.data.tags, after.base.tags, after.state),
                         (None, ("work",), "clean"))

    def test_upload_unknown_base_is_not_clean(self):
        client = UPLOAD["Client"](tags=None, base=UPLOAD["Version"](7, "original", None))
        self.assertEqual(client.state, "pending")

    def test_upload_unverified_recovery_does_not_infer_success(self):
        world = UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", "recover", "serve 2", "deliver 2",
                                "serve 3", "deliver 3", start=UPLOAD["World"](modern=False))
        self.assertEqual((world.client.state, world.client.conflict, world.client.result),
                         ("review", world.history[-1], Review("unresolved")))

    def test_merge_removes_from_both_sides_and_keeps_additions(self):
        result = merge_tags(("shared", "work"), ("local", "work"), ("remote", "shared"))
        self.assertEqual(result, ("local", "remote"))

    def test_merge_divergent_renames_keeps_both_names(self):
        self.assertEqual(merge_tags(("work",), ("office",), ("job",)), ("job", "office"))

    def test_merge_shared_addition_is_one_tag(self):
        self.assertEqual(merge_tags((), ("work",), ("work",)), ("work",))

    def test_merge_membership_truth_table(self):
        for bits, expected in (("000", ()), ("001", ("work",)), ("010", ("work",)),
                               ("011", ("work",)), ("100", ()), ("101", ()),
                               ("110", ()), ("111", ("work",))):
            inputs = tuple(("work",) if bit == "1" else () for bit in bits)
            with self.subTest(case=bits):
                self.assertEqual(merge_tags(*inputs), expected)

    def test_merge_accepts_exactly_fifty(self):
        tags = tuple(f"t{i:02}" for i in range(50))
        self.assertEqual(merge_tags((), tags[:25], tags[25:]), tags)

    def test_merge_over_fifty_requires_review(self):
        tags = tuple(f"t{i:02}" for i in range(51))
        self.assertEqual(merge_tags((), tags[:25], tags[25:]), Review("tag-cap"))

    def test_merge_cap_counts_the_result_not_the_inputs(self):
        tags = tuple(f"t{i:02}" for i in range(51))
        result = merge_tags(tags[:50], tags[1:50], tags[:49] + tags[50:])
        self.assertEqual(result, tags[1:49] + tags[50:])

    def test_reconcile_local_prose_with_remote_rename(self):
        result = reconcile(Content("original", ("work",)), Content("A", ("work",)),
                           Content("original", ("office",)))
        self.assertEqual(result, Content("A", ("office",)))

    def test_reconcile_remote_prose_with_local_tags(self):
        result = reconcile(Content("original", ("work",)), Content("original", ("home",)),
                           Content("peer", ("work",)))
        self.assertEqual(result, Content("peer", ("home",)))

    def test_reconcile_matching_prose_edits_agree(self):
        self.assertEqual(reconcile(Content("original", ()), Content("A", ()), Content("A", ())),
                         Content("A", ()))

    def test_reconcile_competing_prose_requires_review(self):
        self.assertEqual(reconcile(Content("original", ()), Content("A", ()), Content("peer", ())),
                         Review("prose"))

    def test_reconcile_unverified_tags_requires_review(self):
        result = reconcile(Content("original", ("work",)), Content("A", ("Server Future",)),
                           Content("original", ("office",)))
        self.assertEqual(result, Review("normalization"))

    def test_reconcile_unverified_tags_requires_review_with_unchanged_remote_tags(self):
        result = reconcile(Content("original", ("work",)),
                           Content("original", ("Server Future", "work")),
                           Content("peer", ("work",)))
        self.assertEqual(result, Review("normalization"))

    def test_reconcile_uses_acknowledged_raw_spelling(self):
        result = reconcile(Content("original", ("server-future",)),
                           Content("original", ("Server Future",)),
                           Content("peer", ("server-future",)),
                           correspondence=(("Server Future",), ("server-future",)))
        self.assertEqual(result, Content("peer", ("server-future",)))

    def test_reconcile_unknown_base_requires_review(self):
        result = reconcile(Content("original", None), Content("A", None),
                           Content("original", ("office",)))
        self.assertEqual(result, Review("normalization"))

    def test_reconcile_omitted_property_keeps_remote_tags(self):
        result = reconcile(Content("original", ("work",)), Content("A", None),
                           Content("original", ("office", "work")))
        self.assertEqual(result, Content("A", ("office", "work")))

    def test_reconcile_restored_old_tag_is_remote_change(self):
        result = reconcile(Content("original", ("office",)), Content("original", ("office",)),
                           Content("original", ("work",)))
        self.assertEqual(result, Content("original", ("work",)))

    def test_reconcile_propagates_tag_cap_review(self):
        tags = tuple(f"t{i:02}" for i in range(51))
        result = reconcile(Content("original", ()), Content("A", tags[:25]),
                           Content("original", tags[25:]))
        self.assertEqual(result, Review("tag-cap"))


class OutgoingTests(unittest.TestCase):
    """Slice 0c, round 5: the request ID (the server's planned slice 10). The
    traces that broke earlier rounds, now settled by replay or by a lookup,
    and the same traces on a server without the ID, which must end in a
    review, never a wrong merge. Outcomes: what the server and the file end
    with, and what was sent. A phase is asserted only where it is the point."""

    def walk(self, model, events, start, peers=2):
        """Step through events with more peer actions than trace allows."""
        w = start
        for event in events:
            w = model["step"](w, event, model["Bounds"](peers=peers))
        return w

    def drain(self, w, model=None):
        """Deliver everything in order, recovering losses and applying merges;
        self.requests lists each request it puts on the wire."""
        U = model or UPLOAD
        self.requests = []
        for _ in range(64):
            c = w.client
            if w.wire:
                m = w.wire[0]
                event = ("serve " if m.kind in U["REQUESTS"] else "deliver ") + str(m.token)
            elif c.state == "pending":
                event = "dispatch"
            elif c.state in U["LIVE"]:
                event = "recover"
            elif c.state == "stalled":
                event = "resume"
            elif c.state == "merging":
                event = "apply"
            else:
                return w
            v = U["step"](w, event, U["DRAIN"])
            self.requests += [m.kind for m in v.wire if m not in w.wire and m.kind in U["REQUESTS"]]
            w = v
        self.fail("the drain did not end")

    def drain_create(self, w):
        C = CREATE
        self.requests = []
        for _ in range(64):
            c = w.client
            if not w.online:
                event = "connect"
            elif w.wire:
                m = w.wire[0]
                event = ("serve " if m.kind in C["REQUESTS"] else "deliver ") + str(m.token)
            elif c.phase in C["ENDS"]:
                return w
            elif c.live is not None:
                event = "restart/timeout"
            elif c.phase == "stalled":
                event = "resume"
            elif c.phase == "merging":
                event = "apply"
            else:
                event = "dispatch"
            v = C["step"](w, event, C["DRAIN"])
            self.requests += [(m.kind, m.rid) for m in v.wire if m not in w.wire and m.kind in C["REQUESTS"]]
            w = v
        self.fail("the drain did not end")

    def ends(self, w):
        """(server head prose, tags, title), (file prose, tags, title), state."""
        head, c = w.history[-1], w.client
        return (head.text, head.tags, head.title), (c.local, c.tags, c.title), c.state

    def old(self, fresh=False, **changes):
        """A server without the ID; a client whose flag is clear, or fresh: nothing sent to it yet."""
        client = changes.pop("client", UPLOAD["Client"]())
        return UPLOAD["World"](modern=False, evidence=False, client=replace(client, keeps=False, fresh=fresh),
                               **changes)
    # The traces that broke earlier rounds, settled by replay.
    def test_upload_lost_reply_then_peer_revert_keeps_the_revert(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer revert"))
        self.assertEqual((self.ends(w), len(w.history)),
                         ((("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"), 3))

    def test_upload_lost_reply_then_peer_restore_keeps_the_restored_tag(self):
        w = self.drain(UPLOAD["trace"]("tags clear", "dispatch", "serve 1", "drop 1", "peer restore"))
        self.assertEqual(self.ends(w), (("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"))

    def test_upload_412_while_a_peer_wrote_the_same_text_is_not_ours(self):
        w = self.drain(UPLOAD["trace"]("save A", "peer A", "dispatch", "serve 1", "deliver 1"))
        self.assertEqual((self.ends(w), len(w.history), w.client.base.revision),
                         ((("A", ("work",), "Note"), ("A", ("work",), "Note"), "clean"), 2, 8))

    def test_upload_omitted_tags_keep_a_peer_tag_change(self):
        start = UPLOAD["World"](client=UPLOAD["Client"](tags=None))
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer tags", start=start))
        self.assertEqual(self.ends(w), (("A", ("office",), "Note"), ("A", None, "Note"), "clean"))

    def test_upload_unprovable_tags_after_a_lost_reply_need_no_review(self):
        w = self.drain(UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", "peer peer"))
        self.assertEqual(self.ends(w),
                         (("peer", ("server-future",), "Note"), ("peer", ("server-future",), "Note"), "clean"))

    def test_upload_crash_after_a_resend_went_out_keeps_a_peer_revert(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "serve 2", "crash",
                                       "peer revert"))
        self.assertEqual((self.ends(w), len(w.history)),
                         ((("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"), 3))

    def test_upload_purge_before_the_write_kills_the_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "peer purge", "serve 1", "deliver 1", "save B")
        # The peer trashes the node (8), then purges it (9): our write never landed.
        self.assertEqual((w.client.state, w.landed, w.history[-1][:1] + w.history[-1][3:4]),
                         ("dead", frozenset(), (9, "purged")))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))

    def test_upload_replay_with_node_null_kills_the_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer purge", "recover", "serve 2",
                            "deliver 2")
        self.assertEqual((w.client.state, w.landed, w.client.outcome, w.history[-1].revision),
                         ("dead", frozenset({(8, "r1")}), ("r1", 8), 10))

    def test_upload_purge_while_reading_our_write_kills_the_id(self):
        w = self.walk(UPLOAD, ("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                               "deliver 2", "peer purge", "serve 3", "deliver 3"), UPLOAD["World"]())
        self.assertEqual(w.client.state, "dead")

    def test_upload_purge_after_a_final_412_kills_the_id(self):
        w = self.walk(UPLOAD, ("save A", "peer A", "dispatch", "serve 1", "deliver 1", "peer purge", "serve 2",
                               "deliver 2"), UPLOAD["World"]())
        self.assertEqual(w.client.state, "dead")

    def test_upload_replay_with_a_later_head_merges_on_our_write(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer title"))
        self.assertEqual((self.ends(w), self.requests),
                         ((("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"), ["put", "getrev", "get"]))

    def test_upload_replay_at_the_head_is_adopted_without_reading(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1"))
        self.assertEqual((w.client.state, len(w.history), self.requests), ("clean", 2, ["put"]))

    def test_upload_two_copies_apply_once(self):
        w = UPLOAD["trace"]("save A", "dispatch", "recover", "serve 1", "serve 2")
        self.assertEqual((len(w.history), [m.kind for m in w.wire]), (2, ["ok", "replay"]))
        self.assertEqual(self.drain(w).client.state, "clean")

    def test_upload_503_resends_the_same_request_and_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data), ("put", w.client.attempt))
        self.assertEqual(w.client.attempt.rid, "r1")

    def test_upload_500_resends_the_same_request_and_id(self):
        w = UPLOAD["trace"]("save A", "dispatch", "crash 1", "deliver 1")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data.rid, w.client.unresolved), ("put", "r1", True))
        self.assertEqual(self.ends(self.drain(w))[2], "clean")

    def test_upload_applied_504_is_replayed(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "late 1", "deliver 1"))
        self.assertEqual((w.client.state, len(w.history), w.client.base.revision), ("clean", 2, 8))

    def test_upload_faulted_head_read_reads_it_again(self):
        w = UPLOAD["trace"]("save A", "peer A", "dispatch", "serve 1", "deliver 1", "busy 2", "deliver 2")
        self.assertEqual([m.kind for m in w.wire], ["get"])

    def test_upload_faulted_revision_read_reads_it_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                            "deliver 2", "busy 3", "deliver 3")
        self.assertEqual([m.kind for m in w.wire], ["getrev"])

    def test_upload_401_stalls_and_resume_resends_the_same_request(self):
        w = UPLOAD["trace"]("save A", "dispatch", "denied 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.result), ("stalled", "401"))
        w = UPLOAD["step"](w, "resume")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data.rid), ("put", "r1"))

    def test_upload_budget_stalls_and_resume_resets_the_count(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2",
                            "busy 3", "deliver 3", "busy 4", "deliver 4")
        self.assertEqual((w.client.state, w.client.result), ("stalled", "budget"))
        self.assertEqual(UPLOAD["step"](w, "resume").client.sends, 1)

    def test_upload_final_412_merges_a_peer_title_on_e(self):
        w = self.drain(UPLOAD["trace"]("save A", "peer title", "dispatch", "serve 1", "deliver 1"))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"))

    def test_upload_title_conflict_reviews(self):
        w = self.drain(UPLOAD["trace"]("title Mine", "peer title", "dispatch", "serve 1", "deliver 1"))
        self.assertEqual((w.client.state, w.client.result, w.history[-1].title), ("review", Review("title"), "Theirs"))

    def test_upload_trashed_head_is_handed_off_with_our_write_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer trash"))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.base.text), ("handoff", 8, "A"))

    def test_upload_moved_head_is_handed_off_with_our_write_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer move"))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.conflict.parent),
                         ("handoff", 8, UPLOAD["FOLDER"]))

    def test_upload_save_during_merging_is_merged_again_on_apply(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer title", "recover", "serve 2",
                            "deliver 2", "serve 3", "deliver 3", "serve 4", "deliver 4", "save B", "apply")
        self.assertEqual((w.client.local, w.client.title, w.client.base.revision, w.client.state),
                         ("B", "Theirs", 9, "pending"))

    def test_upload_apply_keeps_an_omitted_tags_property_omitted(self):
        start = UPLOAD["World"](client=UPLOAD["Client"](tags=None))
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer title", start=start))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", None, "Theirs"), "clean"))

    def test_upload_400_retires_request_and_sends_the_fix(self):
        w = UPLOAD["trace"]("tags emoji", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error), ("refused", "400"))
        w = self.drain(UPLOAD["step"](w, "tags home"))
        self.assertEqual((self.ends(w)[0], len(w.history)), (("original", ("work-space",), "Note"), 2))

    def test_upload_413_retires_request_and_sends_the_fix(self):
        w = UPLOAD["trace"]("save huge", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error), ("refused", "413"))
        w = UPLOAD["step"](UPLOAD["step"](w, "save A"), "dispatch")
        self.assertEqual((w.client.error, w.client.attempt.rid), (None, "r2"))  # a freeze clears the last refusal
        self.assertEqual(self.ends(self.drain(w))[0], ("A", ("work",), "Note"))

    def test_upload_reordered_tags_are_not_an_edit(self):
        after = UPLOAD["Client"](tags=("work", "office"), base=UPLOAD["Version"](7, "original", ("office", "work")))
        self.assertEqual(after.state, "clean")
        client, put = UPLOAD["Client"](tags=("Server Future", "work")).issue("put")
        client = client.save_tags(("work", "Server Future"))
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), put)
        after, _ = client.receive(reply)
        self.assertEqual((after.state, after.tag_ack), ("clean", (("Server Future", "work"), ("server-future", "work"))))

    def test_upload_kind_refusal_is_a_409(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error, len(w.history)), ("refused", "409", 1))

    def test_upload_refusal_after_newer_save_sends_the_newer_save(self):
        w = UPLOAD["trace"]("save huge", "dispatch", "save A", "serve 1", "deliver 1")
        self.assertEqual(w.client.state, "pending")
        self.assertEqual(self.ends(self.drain(w))[0], ("A", ("work",), "Note"))

    def test_upload_title_change_frees_a_refused_request(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1", "title Mine")
        self.assertEqual((w.client.state, w.client.refused), ("pending", None))

    def test_upload_retry_sends_a_new_request_with_a_new_id(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1", "retry")
        self.assertEqual((w.wire[-1].data.text, w.wire[-1].data.rid), ("kind", "r2"))

    def test_upload_dead_id_sends_nothing_whatever_is_saved(self):
        w = UPLOAD["trace"]("save A", "dispatch", "drop 1", "recover", "peer purge", "save B", "serve 2", "deliver 2")
        self.assertEqual((w.client.state, w.client.error), ("dead", "404"))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))
        self.assertEqual(UPLOAD["step"](w, "save original").client.state, "dead")

    def test_upload_restart_marks_a_frozen_attempt_unresolved(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        client, again = client.recover()
        self.assertEqual((client.unresolved, again.data), (True, put.data))

    # A server without the ID: the same traces end in a review, never a wrong merge.
    def test_old_server_unechoed_404_says_nothing_of_our_write(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer purge", "recover", "serve 2",
                            "deliver 2", start=self.old())
        self.assertEqual((w.client.state, w.client.outcome, w.landed), ("dead", None, frozenset({(8, "r1")})))

    def test_upload_answers_read_out_as_the_wire_carries_them(self):
        w = UPLOAD["trace"]("save A", "dispatch", "recover", "serve 1", "serve 2")
        self.assertEqual([UPLOAD["answer"](m) for m in w.wire],
                         [{"status": 200, "code": None, "replayed": False, "echo": True, "revision": 8,
                           "node_revision": None},
                          {"status": 200, "code": None, "replayed": True, "echo": True, "revision": 8,
                           "node_revision": 8}])
        old = UPLOAD["trace"]("save A", "peer A", "dispatch", "serve 1", start=self.old())
        self.assertEqual(UPLOAD["answer"](old.wire[0]),
                         {"status": 412, "code": "precondition_failed", "replayed": False, "echo": False,
                          "revision": None, "node_revision": None})
    def test_upload_server_answers_wrong_state_before_kind_fixed(self):
        # No server trace has a 409: a replace at the trashed revision is wrong_state,
        # judged before the kind; a replace naming another kind is kind_fixed.
        trashed = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, state="trashed"))
        for text, history, code in (("A", trashed, "wrong_state"), ("kind", trashed, "wrong_state"),
                                    ("kind", trashed[:1], "kind_fixed")):
            attempt = UPLOAD["Attempt"](1, text, history[-1].revision, rid="r1")
            _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, attempt))
            with self.subTest(text=text, code=code):
                self.assertEqual((UPLOAD["answer"](reply)["status"], UPLOAD["answer"](reply)["code"]), (409, code))

    def test_upload_request_id_reused_stops_the_node(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        after, sent = client.receive(UPLOAD["Message"]("reused", put.token, None, True))
        self.assertEqual((after.state, after.error, sent), ("stopped", "request_id_reused", None))

    # Slice 0c, round 8: the server upgrade, replace given-up IDs, the probe, late answers.
    def test_upload_resend_after_an_upgrade_is_uncovered_so_its_412_is_not_final(self):
        # The old build applies the write unstamped (8); after the upgrade the resend's 412 carries
        # the echo, but the request went out on a clear flag: it reviews, keeping the newer save.
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "save original", "upgrade", "recover",
                            "serve 2", "deliver 2", start=self.old())
        self.assertEqual((w.client.covered, w.client.outcome, w.client.keeps), (False, None, True))
        w = self.drain(w)
        self.assertEqual((w.client.state, w.client.result, w.client.local, len(w.history)),
                         ("review", Review("unresolved"), "original", 2))
    def test_upload_refused_replace_that_lands_later_is_settled_by_rule_9(self):
        # N2: x1 is refused (413, the old build) while a copy is out, so it is given up; the user
        # saves; the new build lands the old copy as 8; another Note's echoed answer sets the
        # flag, so x2 is covered and its echoed 412 final. Rule 9: the head, then the lookup
        # finds x1, so our own write is the base, not a peer's: A merges cleanly over it.
        w = UPLOAD["trace"]("save huge", "dispatch", "recover", "serve 2", "deliver 2", start=self.old())
        self.assertEqual((w.client.state, w.client.given_up), ("refused", (("r1", 7, False, None),)))
        w = UPLOAD["trace"]("save A", "upgrade", "serve 1", "drop 1", "elsewhere", start=w)
        w = self.drain(w)
        self.assertEqual((self.ends(w), w.history[1].text, len(w.history)),
                         ((("A", ("work",), "Note"), ("A", ("work",), "Note"), "clean"), "huge", 3))
        self.assertEqual(self.requests[:5], ["put", "get", "lookup", "getrev", "get"])
    def test_upload_late_applied_answer_for_a_given_up_request_settles_it(self):
        # Item 5: the refused request's copy lands after the upgrade; its 200 arrives late.
        w = UPLOAD["trace"]("save huge", "dispatch", "recover", "serve 2", "deliver 2", "upgrade", "serve 1",
                            "deliver 1", start=self.old())
        self.assertEqual((w.client.state, w.client.base.revision, w.client.given_up), ("clean", 8, ()))
    def test_upload_late_replay_for_a_given_up_id_leaves_refused(self):
        a = UPLOAD["Attempt"](1, "huge", 7, rid="r1")
        client = UPLOAD["Client"](local="huge", phase="refused", refused=a, error="413", ids=1,
                                  given_up=(("r1", 7, False, None),))
        node = UPLOAD["INITIAL"]._replace(revision=8, text=None)
        after, _ = client.receive(UPLOAD["Message"]("replay", 9, (8, node), True, "r1"))
        self.assertEqual((after.phase, after.refused, after.given_up, after.state),
                         ("idle", None, (("r1", 7, False, 8),), "pending"))

    def test_upload_fresh_client_probes_before_its_first_write(self):
        fresh = UPLOAD["World"](client=UPLOAD["Client"](keeps=False, fresh=True), evidence=False)
        w = UPLOAD["trace"]("save A", "dispatch", start=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.phase), (["lookup"], "probing"))
        w = UPLOAD["trace"]("serve 1", "deliver 1", start=w)
        self.assertEqual((w.wire[-1].kind, w.client.keeps, w.client.covered, w.client.fresh), ("put", True, True, False))
        # The flag learnt, the next freeze sends at once.
        w = UPLOAD["trace"]("serve 2", "deliver 2", "save B", "dispatch", start=w)
        self.assertEqual([m.kind for m in w.wire], ["put"])

    def test_upload_probe_unanswered_within_the_budget_sends_the_write_uncovered(self):
        fresh = UPLOAD["World"](client=UPLOAD["Client"](keeps=False, fresh=True), evidence=False)
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2", "busy 3",
                            "deliver 3", start=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.covered, w.client.sends), (["put"], False, 4))
    def test_upload_probe_answered_404_sends_the_write_uncovered(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "deliver 1", start=self.old(fresh=True))
        self.assertEqual((w.wire[-1].kind, w.client.keeps, w.client.covered, w.client.fresh), ("put", False, False, False))
    def test_upload_faulted_probe_is_asked_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", start=self.old(fresh=True))
        self.assertEqual(([(m.kind, m.data) for m in w.wire], w.client.phase), ([("lookup", "q2")], "probing"))
    def test_old_server_moved_head_is_not_adopted(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer move", start=self.old()))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    def test_upload_lookup_answered_404_keeps_the_id_to_ask(self):
        # Item 4: a plain 404 is an older server: the flag clears, nothing is final, and the
        # given-up ID is not marked: it is asked again once the server keeps the contract.
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        head = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        client = UPLOAD["Client"](local="A", phase="looking", attempt=a, token=3, conflict=head,
                                  given_up=(("r1", 7, False, None),), outcome=("r2", None))
        after, _ = client.receive(UPLOAD["Message"]("404", 3, "lookup"))
        self.assertEqual((after.phase, after.result, after.given_up, after.keeps),
                         ("review", Review("unresolved"), (("r1", 7, False, None),), False))

    def test_upload_uncovered_id_not_found_is_kept_unknown(self):
        # B: an uncovered given-up ID's unknown_request is not final; it is kept, and reviews.
        a = UPLOAD["Attempt"](2, "A", 7, rid="r2")
        head = UPLOAD["INITIAL"]._replace(revision=8, text="peer")
        client = UPLOAD["Client"](local="A", phase="looking", attempt=a, token=3, conflict=head,
                                  given_up=(("r1", 7, False, None),), outcome=("r2", None))
        after, _ = client.receive(UPLOAD["Message"]("unknown", 3))
        self.assertEqual((after.phase, after.result, after.given_up),
                         ("review", Review("unresolved"), (("r1", 7, False, "unknown"),)))
    def test_upload_lookup_of_a_purged_node_shows_no_node(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("lookup", 1, "r1"), purged=True,
                                   stamps=frozenset({("r1", 8)}))
        self.assertEqual((reply.kind, reply.data), ("found", (8, None)))

    def test_upload_server_refuses_an_id_reused_with_another_if_match(self):
        history = (UPLOAD["INITIAL"], UPLOAD["INITIAL"]._replace(revision=8, text="A"))
        attempt = UPLOAD["Attempt"](1, "B", 8, rid="r1")
        _, reply = UPLOAD["serve"](history, UPLOAD["Message"]("put", 1, attempt), stamps=frozenset({("r1", 8)}))
        self.assertEqual((UPLOAD["answer"](reply)["status"], UPLOAD["answer"](reply)["code"]), (409, "request_id_reused"))

    def test_old_server_lost_reply_then_peer_revert_reviews(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer revert", start=self.old()))
        self.assertEqual((self.ends(w), w.client.result),
                         ((("original", ("work",), "Note"), ("A", ("work",), "Note"), "review"), Review("unresolved")))

    def test_old_server_412_after_a_lost_reply_is_not_final(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", start=self.old()))
        self.assertEqual((w.client.state, w.client.result, w.client.outcome, len(w.history)),
                         ("review", Review("unresolved"), None, 3))

    def test_old_server_unprovable_tags_after_a_lost_reply_review(self):
        w = self.drain(UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", start=self.old()))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    def test_old_server_head_equal_to_the_attempt_is_adopted(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", start=self.old()))
        self.assertEqual((w.client.state, w.client.base.revision, self.requests), ("clean", 8, ["put", "get"]))

    def test_old_server_adopts_only_while_the_latest_save_is_the_attempt(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "save B", start=self.old()))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    def test_old_server_412_with_every_send_answered_merges_on_e(self):
        w = self.drain(UPLOAD["trace"]("save A", "peer title", "dispatch", "serve 1", "deliver 1", start=self.old()))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"))

    def test_old_server_omitted_tags_and_a_peer_tag_change_review(self):
        start = self.old(client=UPLOAD["Client"](tags=None))
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer tags", start=start))
        self.assertEqual((w.client.state, w.client.result), ("review", Review("unresolved")))

    # Create.
    REFUSED_CHILD = ("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                     "serve 2", "deliver 2")

    def created(self, payload):
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        return client.receive(reply)

    def test_create_refused_child_that_lands_later_is_found_by_lookup(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base, self.requests),
                         ("established", w.server.node, [("lookup", "c1"), ("getrev", None), ("get", None)]))
    def test_create_refused_child_saved_again_is_found_by_lookup(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "folder made", "serve 1", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base.payload.body, w.client.local.body, w.server.node.revision),
                         ("established", "A", "B", 1))

    def test_create_refusal_then_a_late_applied_answer_settles_at_once(self):
        # Item 5: copy 2 is refused for its parent while copy 1 is out; the folder is made and
        # copy 1 lands; its 201 arrives after the refusal. It is the truth: the node is ours.
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "folder made", "serve 1", "deliver 2", server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.given_up), ("refused", (("c1", CREATE["PROJECT_ID"], True, None),)))
        w = CREATE["step"](w, "deliver 1")
        self.assertEqual((w.client.phase, w.client.base, w.client.given_up, w.client.error),
                         ("established", w.server.node, (), "409"))
    def test_create_applied_then_refusal_keeps_the_node(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 1", "folder made", "serve 2", "deliver 2", "deliver 1",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.base, w.client.error), ("established", w.server.node, None))

    def test_create_lost_201_then_peer_edit_merges_on_revision_1(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer edit", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.body, w.client.base), ("established", "peer", w.server.node))

    def test_create_lost_201_then_peer_title_merges_cleanly(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer title", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.title), ("established", "Theirs"))

    def test_create_lost_201_then_peer_trash_is_handed_off_with_revision_1(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer trash", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base, w.client.detail.state),
                         ("handoff", CREATE["Node"](CREATE["Payload"]()), "trashed"))

    def test_create_child_handoff_carries_its_parent(self):
        w = self.drain_create(CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "serve 1",
                                              "drop 1", "peer trash", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base.payload.parent), ("handoff", CREATE["PROJECT_ID"]))

    def test_create_replay_with_node_null_is_a_dead_id(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer purge", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.detail, w.client.outcome), ("handoff", "404", ("c1", 1)))

    def test_create_replay_at_revision_1_is_adopted_without_reading(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base, self.requests),
                         ("established", w.server.node, [("create", "c1")]))

    def test_create_first_412_with_the_echo_is_not_ours(self):
        other = CREATE["Node"](CREATE["Payload"](title="Other"))
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                              server=CREATE["Server"](node=other)))
        self.assertEqual((w.client.phase, w.client.result, self.requests), ("review", Review("identity"), []))

    def test_create_peer_props_change_reviews_fields(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer props", "drop 1",
                                              "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.result, w.client.base.revision),
                         ("review", Review("fields"), 1))

    def test_create_faulted_lookup_is_asked_again(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", "dispatch", "busy 4", "deliver 4", "dispatch",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, [(m.kind, m.rid) for m in w.wire]), ("looking", [("lookup", "c1")]))
    def test_create_faulted_read_is_read_again(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer edit", "drop 1", "restart/timeout",
                            "dispatch", "serve 2", "deliver 2", "dispatch", "busy 3", "deliver 3", "dispatch")
        self.assertEqual((w.client.phase, [m.kind for m in w.wire]), ("fetching", ["getrev"]))

    def test_create_401_keeps_the_create_frozen_and_resume_resends(self):
        w = CREATE["trace"]("capture", "save B", "connect", "dispatch", "denied 1", "deliver 1", "save A",
                            "resume", "dispatch")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].rid, w.wire[-1].data.body), ("create", "c1", "B"))

    def test_create_reordered_tags_keep_the_acknowledgment(self):
        payload = CREATE["Payload"](tags=("Server Future", "work"))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("work", "Server Future")))
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        self.assertEqual((after.phase, after.tag_ack),
                         ("established", (("Server Future", "work"), ("server-future", "work"))))

    def fallback_read(self, frozen, head, local=None):
        """A create on a server without the ID, a send unresolved, reading the head after a 412."""
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=local or frozen, frozen=frozen,
                                  rid="c1", live=1, unresolved=True)
        return client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], head))

    def test_old_server_adopts_only_revision_1_exactly_as_the_create_stores(self):
        mine = CREATE["Payload"](tags=("Work Space",))
        stored = replace(mine, tags=("work-space",))
        self.assertEqual(self.fallback_read(mine, CREATE["Node"](stored)).phase, "established")
        for head in (CREATE["Node"](replace(stored, title="Other")), CREATE["Node"](stored, 2),
                     CREATE["Node"](replace(stored, parent=CREATE["PROJECT_ID"])),
                     CREATE["Node"](replace(stored, tags=("office",)))):
            with self.subTest(head=head):
                self.assertEqual(self.fallback_read(mine, head).result, Review("identity"))
        task = CREATE["Payload"](kind="task")
        self.assertEqual(self.fallback_read(task, CREATE["Node"](replace(task, props=(("status", "TODO"),)))).phase,
                         "established")

    def test_create_201_trusts_server_filled_props(self):
        after = self.created(CREATE["Payload"](kind="task"))
        self.assertEqual((after.phase, after.base.payload.props), ("established", (("status", "TODO"),)))

    def test_create_400_retires_request_and_sends_the_fix(self):
        w = CREATE["trace"]("capture", "tags emoji", "connect", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.error), ("refused", "400"))
        w = self.drain_create(CREATE["step"](w, "tags home"))
        self.assertEqual((w.client.phase, w.server.node.payload.tags), ("established", ("work-space",)))

    def test_create_title_change_frees_a_refused_create(self):
        w = CREATE["trace"]("capture", "save huge", "connect", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.error), ("refused", "413"))
        self.assertEqual(CREATE["step"](w, "title Mine").client.phase, "queued")

    def test_create_invalid_parent_is_refused_and_retried_with_a_new_id(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "serve 1", "deliver 1",
                            "folder made", "retry", server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.error, w.client.given_up, w.client.outcome), ("409", (), ("c1", None)))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, self.requests[0]), ("established", ("create", "c2")))

    def test_create_rule_9_asks_after_the_echoed_412_then_reads_the_head(self):
        # The folder is trashed; x1 is refused invalid_parent while a copy is out; the folder
        # comes back and the copy lands, its 201 lost; the user edits, so x2 is frozen, and
        # gets an echoed 412: rule 9's evidence. x1 is asked about, found, and only then is
        # the head read; A, x1's text there once, is ours.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "save B", "dispatch",
                            "serve 3", "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base == w.server.node, w.server.node.payload.body,
                          w.server.older, w.client.local.body), ("established", True, "A", (), "B"))
        self.assertEqual(self.requests, [("lookup", "c1"), ("getrev", None), ("get", None)])
    def test_create_rule_9_not_so_far_after_an_echoed_412_is_final_and_not_ours(self):
        # The ID was used and purged before; x1, refused for its tags while a copy was out,
        # is given up; x2 gets an echoed 412; x1 is not found, which the 412 makes final.
        # The node is not ours: an identity review, with no head read (item 6).
        w = CREATE["trace"]("capture", "tags emoji", "connect", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "deliver 2", "tags home", "dispatch", "serve 3", "deliver 3",
                            server=CREATE["Server"](reserved=True))
        self.assertEqual(w.client.given_up, (("c1", None, True, None),))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.result, w.client.given_up), ("review", Review("identity"), ()))
        self.assertEqual([r for r in self.requests if r[0] != "create"], [("lookup", "c1")])
    def test_create_n1_asks_no_lookup_before_the_412_and_finds_its_create_after(self):
        # x1 is given up for x2 while a copy of x1 is out; x2 is sent. No lookup is asked
        # before x2's echoed 412: an unknown_request then would prove nothing. x1's copy
        # lands, its 201 lost, x2 gets the 412, and only then is x1 asked about, found, and A ours.
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "folder made", "dispatch",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual(([m.kind for m in w.wire], w.client.phase), (["create", "create"], "creating"))
        for event in ("serve 1", "drop 1", "serve 3", "deliver 3"):
            w = CREATE["step"](w, event)
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome, w.client.base == w.server.node),
                         ("established", ("c1", 1), True))
        self.assertEqual(self.requests[:2], [("lookup", "c1"), ("getrev", None)])
    def test_create_answers_read_out_as_the_wire_carries_them(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "retry", "dispatch", "serve 3",
                            server=CREATE["Server"](parent_valid=False))
        self.assertEqual([CREATE["answer"](m) for m in w.wire],
                         [{"status": 201, "code": None, "replayed": False, "echo": True, "revision": 1,
                           "node_revision": None},
                          {"status": 412, "code": "precondition_failed", "replayed": False, "echo": True,
                           "revision": None, "node_revision": None}])

    def test_create_given_up_id_is_asked_never_sent_again(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False))
        self.drain_create(w)
        self.assertNotIn(("create", "c1"), self.requests)
        self.assertIn(("lookup", "c1"), self.requests)
    def test_create_second_given_up_id_is_found_after_the_first_is_unknown(self):
        w = CREATE["trace"](*self.REFUSED_CHILD, "drop 1", "retry", "dispatch", "restart/timeout", "dispatch",
                            "serve 4", "deliver 4", "folder made", "serve 3", "drop 3", "retry", "dispatch", "serve 5",
                            "deliver 5", server=CREATE["Server"](parent_valid=False))
        self.assertEqual([g[0] for g in w.client.given_up], ["c1", "c2"])
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome, [r for k, r in self.requests if k == "lookup"]),
                         ("established", ("c2", 1), ["c1", "c2"]))
    def test_create_revision_1_recovery_keeps_the_tag_correspondence(self):
        w = self.drain_create(CREATE["trace"]("capture", "tags future", "connect", "dispatch", "serve 1",
                                              "peer edit", "drop 1", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.body, w.client.local.tags),
                         ("established", "peer", ("server-future",)))

    def test_create_apply_keeps_an_omitted_tags_property_omitted(self):
        w = self.drain_create(CREATE["trace"]("capture untagged", "connect", "dispatch", "serve 1", "peer title",
                                              "drop 1", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.title, w.client.local.tags), ("established", "Theirs", None))

    def test_create_restart_marks_a_frozen_create_unresolved(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "restart/timeout")
        self.assertEqual((w.client.unresolved, w.client.rid), (True, "c1"))

    # A server without the ID.
    def test_create_resend_after_an_upgrade_adopts_our_own_node(self):
        # The old build makes the node unstamped; after the upgrade the resend's 412 carries the
        # echo, but the create went out on a clear flag: the fallback adopts it, provably ours.
        w = CREATE["trace"]("capture", "connect", "dispatch", "restart/timeout", "dispatch", "serve 1", "upgrade",
                            "serve 2", "deliver 2", server=CREATE["Server"](modern=False))
        self.assertEqual((w.client.phase, w.client.covered, w.client.keeps), ("checking", False, True))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base), ("established", w.server.node))

    def test_create_refused_child_landing_after_the_upgrade_is_found_by_lookup(self):
        # A refusal without the echo still gives the ID up (B): its copy, landed by the new build,
        # is stamped; another Note's echoed answer sets the flag, so the next create is covered,
        # and after its echoed 412 the lookup finds the earlier one.
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "upgrade", "folder made", "serve 1", "drop 1",
                            "elsewhere", server=CREATE["Server"](modern=False, parent_valid=False))
        self.assertEqual(w.client.given_up, (("c1", CREATE["PROJECT_ID"], False, None),))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.outcome, w.client.base == w.server.node), ("established", ("c1", 1), True))
    def test_create_refused_child_landed_before_the_upgrade_reviews_unresolved(self):
        # C: the old build lands the copy unstamped; the lookup cannot find it, and an uncovered
        # create's not-so-far proves nothing: the earlier create's outcome is unknown.
        w = CREATE["trace"](*self.REFUSED_CHILD, "save B", "folder made", "serve 1", "drop 1", "upgrade", "elsewhere",
                            server=CREATE["Server"](modern=False, parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.result, w.client.given_up),
                         ("review", Review("unresolved"), (("c1", CREATE["PROJECT_ID"], False, "unknown"),)))
    def test_create_faulted_probe_is_asked_again(self):
        fresh = CREATE["Client"](keeps=False, fresh=True)
        w = CREATE["trace"]("capture", "connect", "dispatch", "busy 1", "deliver 1", "dispatch",
                            server=CREATE["Server"](modern=False), client=fresh)
        self.assertEqual(([(m.kind, m.rid) for m in w.wire], w.client.phase), ([("lookup", "q2")], "probing"))
        for event in ("busy 2", "deliver 2", "dispatch", "busy 3", "deliver 3", "dispatch"):
            w = CREATE["step"](w, event)
        # One request left: the create goes, uncovered.
        self.assertEqual(([m.kind for m in w.wire], w.client.covered, w.client.sends), (["create"], False, 4))

    def test_create_fresh_client_probes_once(self):
        fresh = CREATE["Client"](keeps=False, fresh=True)
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1", "dispatch",
                            server=CREATE["Server"](), client=fresh)
        self.assertEqual(([m.kind for m in w.wire], w.client.keeps, w.client.covered, w.client.fresh),
                         (["create"], True, True, False))
    def test_create_late_replay_for_a_given_up_id_leaves_refused(self):
        # Item 5: c1, refused while a copy was out, is given up; a late replay of c1 says it
        # landed: the client leaves Refused, to settle it after its next create's 412.
        payload = CREATE["Payload"]()
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="refused", local=payload, refused=payload,
                                  ids=1, given_up=(("c1", None, True, None),), error="400")
        node = CREATE["Node"](payload)
        after = client.receive(CREATE["Message"]("replay", 7, CREATE["NOTE_ID"], (1, node), "c1", True))
        self.assertEqual((after.phase, after.refused, after.given_up), ("queued", None, (("c1", None, True, 1),)))

    def test_create_lookup_answered_404_is_an_older_server(self):
        payload = CREATE["Payload"]()
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="looking", local=payload, frozen=payload, rid="c2",
                                  live=1, outcome=("c2", None), given_up=(("c1", None, True, None),))
        after = client.receive(CREATE["Message"]("404", 1, CREATE["NOTE_ID"], None, "c1"))
        self.assertEqual((after.phase, after.result, after.keeps), ("review", Review("identity"), False))

    def test_create_given_up_create_under_an_earlier_parent_hands_off_as_a_move(self):
        # x1, under the project, is given up; the user now wants the Note at the top level; x1
        # lands; x2's echoed 412; x1 is found: the node is ours, under the project: a move (0d).
        w = CREATE["trace"](*self.REFUSED_CHILD, "parent none", "folder made", "serve 1", "drop 1", "dispatch",
                            "serve 3", "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base.payload.parent, w.client.frozen.parent),
                         ("handoff", CREATE["PROJECT_ID"], None))

    def test_create_replay_of_a_purged_node_shows_no_node(self):
        node = CREATE["Node"](CREATE["Payload"](), 3, "purged")
        server = CREATE["Server"](node=node, reserved=True, stamps=frozenset({("c1", 1)}))
        _, reply = server.handle(CREATE["Message"]("create", 1, CREATE["NOTE_ID"], CREATE["Payload"](), "c1"))
        self.assertEqual((reply.kind, reply.data), ("replay", (1, None)))

    def test_old_server_lost_201_is_adopted_when_provably_ours(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "restart/timeout", server=CREATE["Server"](modern=False)))
        self.assertEqual((w.client.phase, w.client.base, self.requests),
                         ("established", w.server.node, [("create", "c1"), ("get", None)]))

    def test_old_server_lost_201_then_peer_edit_reviews_identity(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "peer edit", "drop 1",
                                              "restart/timeout", server=CREATE["Server"](modern=False)))
        self.assertEqual((w.client.phase, w.client.result, w.server.node.payload.body),
                         ("review", Review("identity"), "peer"))

    def test_old_server_refused_child_that_lands_later_reviews_identity(self):
        # Without the ID: c1, refused for its parent while a copy is out, is given up all the same
        # (B); its copy lands, its 201 lost; c2's 412 has no echo: an identity review, c1 still open.
        w = CREATE["trace"](*self.REFUSED_CHILD, "folder made", "serve 1", "drop 1", "retry", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](parent_valid=False, modern=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.result, w.client.given_up),
                         ("review", Review("identity"), (("c1", CREATE["PROJECT_ID"], False, None),)))
    def test_old_server_first_412_reads_the_node_and_reviews(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                                              server=CREATE["Server"](node=CREATE["Node"](CREATE["Payload"]()),
                                                                      modern=False)))
        self.assertEqual((w.client.phase, w.client.result, self.requests), ("review", Review("identity"), [("get", None)]))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    unittest.main()
