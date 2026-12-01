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
                                "dispatch", "serve 2", "deliver 2",
                                server=CREATE["Server"](node=remote, older=(first,)))
        self.assertEqual((world.client.phase, world.client.detail), ("review", remote))

    def test_create_normalized_recovery_establishes(self):
        payload = CREATE["Payload"](tags=("Work Space",))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1,
                                  doubtful=(payload,))
        remote = CREATE["Node"](replace(payload, tags=("work-space",)), 3)
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertIsNone(after.base)  # past revision 1, nothing is adopted unread
        after, probe = after.issue()
        first = CREATE["Node"](replace(payload, tags=("work-space",)))
        after = after.receive(CREATE["Message"]("rev", probe.token, CREATE["NOTE_ID"], first))
        self.assertEqual((after.phase, after.base), ("established", remote))

    def test_create_unknown_recovery_requires_review(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1,
                                  doubtful=(payload,))
        remote = CREATE["Node"](replace(payload, tags=("server-future",)))
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertEqual((after.phase, after.detail, after.base, after.candidate, after.result),
                         ("review", remote, None, remote, Review("unavailable")))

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
        client, _ = UPLOAD["Client"](tags=("Server Future",)).issue("put")
        client, _ = client.recover()
        remote = UPLOAD["Version"](8, "original", ("server-future",))
        after, probe = client.receive(UPLOAD["Message"]("read", client.token, remote))
        after, _ = after.receive(UPLOAD["Message"]("rev", probe.token, remote))
        self.assertEqual((after.state, after.conflict, after.result),
                         ("review", remote, Review("unavailable")))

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
    """Slice 0c: the review's traces (B2, B3, O1-O4, T5) and its second
    review's, as outcomes: what the server and the file end with, and what
    was sent. A phase is asserted only where the phase is the point."""

    def drain(self, w, model=None):
        """Deliver everything in order, recovering losses and applying merges."""
        U = model or UPLOAD
        for _ in range(64):
            c = w.client
            if w.wire:
                m = w.wire[0]
                event = ("serve " if m.kind in ("put", "get", "getrev") else "deliver ") + str(m.token)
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
            w = U["step"](w, event, U["DRAIN"])
        self.fail("the drain did not end")

    def drain_create(self, w):
        C = CREATE
        for _ in range(64):
            c = w.client
            if not w.online:
                event = "connect"
            elif w.wire:
                m = w.wire[0]
                event = ("serve " if m.kind in ("create", "get", "getrev") else "deliver ") + str(m.token)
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
            w = C["step"](w, event, C["DRAIN"])
        self.fail("the drain did not end")

    def ends(self, w):
        """(server head prose, tags, title), (file prose, tags, title), state."""
        head, c = w.history[-1], w.client
        return (head.text, head.tags, head.title), (c.local, c.tags, c.title), c.state

    # B2: recovery merges on the true base, revision expected + 1.
    def test_upload_lost_reply_then_peer_revert_keeps_the_revert(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer revert"))
        self.assertEqual((self.ends(w), len(w.history)),
                         ((("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"), 3))

    def test_upload_lost_reply_then_peer_restore_keeps_the_restored_tag(self):
        w = self.drain(UPLOAD["trace"]("tags clear", "dispatch", "serve 1", "drop 1", "peer restore"))
        self.assertEqual((self.ends(w), len(w.history)),
                         ((("original", ("work",), "Note"), ("original", ("work",), "Note"), "clean"), 3))

    def test_upload_lost_reply_then_peer_edit_needs_no_review(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer"))
        self.assertEqual(self.ends(w), (("peer", ("work",), "Note"), ("peer", ("work",), "Note"), "clean"))

    def test_upload_peer_write_first_keeps_the_original_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "peer peer"))
        self.assertEqual((w.client.state, w.client.result, w.history[-1].text), ("review", Review("prose"), "peer"))

    def test_upload_metadata_revision_is_not_ours(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "peer retag"))
        self.assertEqual(self.ends(w), (("A", ("office",), "Note"), ("A", ("office",), "Note"), "clean"))

    def test_upload_probe_404_after_a_purge_is_not_a_merge(self):
        w, two = UPLOAD["World"](), UPLOAD["Bounds"](peers=2)
        for event in ("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                      "peer purge", "deliver 2"):
            w = UPLOAD["step"](w, event, two)
        w = self.drain(w)
        self.assertEqual((w.client.local, w.client.error, w.client.state), ("A", "404", "dead"))

    def test_upload_head_equal_to_attempt_is_adopted_without_probe(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer A", "recover", "serve 2", "deliver 2")
        self.assertEqual((w.client.state, w.client.base.revision, w.wire), ("clean", 9, ()))

    # Item 1 of the second review: omitted tags keep a peer's tag change.
    def test_upload_omitted_tags_keep_a_peer_tag_change(self):
        w, two = UPLOAD["World"](client=UPLOAD["Client"](tags=None)), UPLOAD["Bounds"](peers=2)
        for event in ("save A", "dispatch", "tags clear", "drop 1", "peer A", "peer tags", "recover"):
            w = UPLOAD["step"](w, event, two)
        w = self.drain(w)
        self.assertEqual((w.history[-1].tags, w.client.state), (("office",), "clean"))

    def test_upload_omitted_tags_read_with_other_tags_is_not_ours(self):
        attempt = UPLOAD["Attempt"](1, "A", 7, None)
        client = UPLOAD["Client"](local="A", tags=(), attempt=attempt, phase="checking", token=1, sends=2,
                                  unresolved=True)
        head = UPLOAD["Version"](8, "A", ("office",))
        after, _ = client.receive(UPLOAD["Message"]("read", 1, head))
        self.assertEqual((after.base, after.attempt), (UPLOAD["INITIAL"], attempt))

    def test_upload_omitted_tags_copy_with_other_tags_is_not_ours(self):
        attempt = UPLOAD["Attempt"](1, "A", 7, None)
        head = UPLOAD["Version"](9, "peer", ("office",))
        client = UPLOAD["Client"](local="A", tags=(), attempt=attempt, phase="probing", token=1,
                                  conflict=head, sends=3)
        after, _ = client.receive(UPLOAD["Message"]("rev", 1, UPLOAD["Version"](8, "A", ("office",))))
        self.assertEqual((after.base, after.result), (UPLOAD["INITIAL"], Review("prose")))

    # Item 3: merging carries the true base; apply takes the head.
    def test_upload_apply_takes_the_head_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer"))
        w = self.drain(UPLOAD["step"](w, "save B"))
        self.assertEqual((w.history[-1], w.client.state), (UPLOAD["Version"](10, "B", ("work",)), "clean"))

    def test_upload_save_during_merging_is_merged_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover",
                            "serve 2", "deliver 2", "serve 3", "deliver 3", "title Mine", "apply")
        w = self.drain(w)
        self.assertEqual(self.ends(w), (("peer", ("work",), "Mine"), ("peer", ("work",), "Mine"), "clean"))

    # B3: a definite refusal retires the frozen request.
    def test_upload_400_retires_request_and_sends_the_fix(self):
        w = UPLOAD["trace"]("tags emoji", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error, w.client.attempt), ("refused", "400", None))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))
        w = self.drain(UPLOAD["step"](w, "tags home"))
        self.assertEqual((w.history[-1].tags, w.client.state), (("work-space",), "clean"))

    def test_upload_413_retires_request_and_sends_the_fix(self):
        w = UPLOAD["trace"]("save huge", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error, w.client.attempt), ("refused", "413", None))
        w = UPLOAD["step"](UPLOAD["step"](w, "save B"), "dispatch")
        self.assertEqual((w.client.error, w.wire[-1].data.text), (None, "B"))

    def test_upload_409_is_refused(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        after, effect = client.receive(UPLOAD["Message"]("409", put.token))
        self.assertEqual((after.state, after.error, after.attempt, effect), ("refused", "409", None, None))

    def test_upload_404_on_replace_is_refused(self):
        w = UPLOAD["trace"]("save A", "peer purge", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error), ("dead", "404"))

    def test_upload_refusal_after_newer_save_sends_the_newer_save(self):
        w = self.drain(UPLOAD["trace"]("tags emoji", "dispatch", "tags home", "serve 1", "deliver 1"))
        self.assertEqual((w.history[-1].tags, w.client.state), (("work-space",), "clean"))

    def test_upload_title_change_frees_a_refused_request(self):
        w = UPLOAD["trace"]("tags emoji", "dispatch", "serve 1", "deliver 1", "title Mine")
        self.assertIn("dispatch", dict(UPLOAD["edges"](w)))

    def test_upload_retry_sends_a_new_request_from_the_latest_save(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        refused, _ = client.receive(UPLOAD["Message"]("409", put.token))
        after, again = refused.retry()
        self.assertEqual((again.kind, again.data.text, again.data is put.data, after.error),
                         ("put", "A", False, None))

    # O1: lifecycle and parent; the handoff carries the true base.
    def test_upload_trashed_head_is_handed_off_with_our_write_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer trash", "recover"))
        self.assertEqual((w.client.state, w.client.base.revision, w.client.conflict.state, len(w.history)),
                         ("handoff", 8, "trashed", 3))

    def test_upload_moved_head_is_handed_off_with_our_write_as_base(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer move", "recover"))
        self.assertEqual((w.client.state, w.client.base.revision, len(w.history)), ("handoff", 8, 3))

    # 5xx, 401 and the budget.
    def test_upload_503_resends_the_frozen_request(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1")
        self.assertEqual([(m.kind, m.data) for m in w.wire], [("put", w.client.attempt)])

    def test_upload_500_reads_before_resending(self):
        w = UPLOAD["trace"]("save A", "dispatch", "crash 1", "deliver 1")
        self.assertEqual([m.kind for m in w.wire], ["get"])

    def test_upload_applied_504_is_adopted_by_reading(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "late 1", "deliver 1"))
        self.assertEqual((len(w.history), w.client.state, w.client.base.revision), (2, "clean", 8))

    def test_upload_faulted_read_is_read_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "recover", "busy 2", "deliver 2")
        self.assertEqual([m.kind for m in w.wire], ["get"])
        w = self.drain(w)
        self.assertEqual((len(w.history), w.client.state), (2, "clean"))

    def test_upload_401_keeps_the_attempt_and_reads_on_resume(self):
        w = UPLOAD["trace"]("save A", "dispatch", "denied 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.result, getattr(w.client.attempt, "text", None), w.wire),
                         ("stalled", "401", "A", ()))
        w = UPLOAD["step"](w, "resume")
        self.assertEqual([m.kind for m in w.wire], ["get"])
        w = self.drain(w)
        self.assertEqual(self.ends(w), (("A", ("work",), "Note"), ("A", ("work",), "Note"), "clean"))

    def test_upload_budget_stalls_a_slow_link(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2",
                            "busy 3", "deliver 3", "busy 4", "deliver 4")
        self.assertEqual((w.client.phase, w.client.result, w.wire), ("stalled", "budget", ()))
        w = UPLOAD["step"](w, "resume")
        self.assertEqual([m.kind for m in w.wire], ["get"])

    # Item 4: the title is a sent field, merged as one value.
    def test_upload_peer_title_merges_cleanly(self):
        w = self.drain(UPLOAD["trace"]("save A", "dispatch", "peer title"))
        self.assertEqual(self.ends(w), (("A", ("work",), "Theirs"), ("A", ("work",), "Theirs"), "clean"))

    def test_upload_title_conflict_reviews(self):
        w = self.drain(UPLOAD["trace"]("title Mine", "dispatch", "peer title"))
        self.assertEqual((w.client.state, w.client.result, w.history[-1].title),
                         ("review", Review("title"), "Theirs"))

    # T5: reordering the same tags is not an edit.
    def test_upload_reordered_tags_are_not_an_edit(self):
        client, request = UPLOAD["Client"](tags=("Server Future", "work")).issue("put")
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        after = client.receive(reply)[0].save_tags(("work", "Server Future"))
        self.assertEqual(after.state, "clean")

    def test_upload_reorder_during_flight_keeps_acknowledgment(self):
        client, request = UPLOAD["Client"](tags=("Server Future", "work")).issue("put")
        client = client.save_tags(("work", "Server Future"))
        _, reply = UPLOAD["serve"]((UPLOAD["INITIAL"],), request)
        self.assertEqual(client.receive(reply)[0].state, "clean")

    # Create: refusals, O2, O1, O3, O4, T5.
    def created(self, payload):
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        _, reply = CREATE["Server"]().handle(request)
        return client.receive(reply)

    def test_create_400_retires_request_and_sends_the_fix(self):
        bad = CREATE["Payload"](tags=("❤️",))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=bad).issue()
        _, reply = CREATE["Server"]().handle(request)
        after = client.receive(reply)
        self.assertEqual((after.phase, after.error, after.frozen), ("refused", "400", None))
        fixed = replace(after, local=replace(bad, tags=("heart",))).after_save()
        _, retry = fixed.issue()
        self.assertEqual(retry.data.tags, ("heart",))

    def test_create_title_change_frees_a_refused_create(self):
        w = CREATE["trace"]("capture", "tags emoji", "connect", "dispatch", "serve 1", "deliver 1", "title Mine")
        self.assertIn("dispatch", dict(CREATE["enabled"](w)))

    def test_create_413_is_refused(self):
        w = CREATE["trace"]("capture", "save huge", "connect", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.phase, w.client.error, w.server.node), ("refused", "413", None))

    def test_create_invalid_parent_is_refused_and_retried(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "serve 1",
                            "deliver 1", server=CREATE["Server"](parent_valid=False))
        self.assertEqual((w.client.phase, w.client.error, w.server.node), ("refused", "409", None))
        w = CREATE["step"](CREATE["step"](w, "retry"), "dispatch")
        self.assertEqual((w.wire[-1].kind, w.wire[-1].data), ("create", w.client.local))

    def test_create_lost_201_then_peer_edit_merges_on_revision_1(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "peer edit", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.body, w.client.base), ("established", "peer", w.server.node))

    def test_create_lost_201_then_peer_title_merges_cleanly(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "peer title", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.title, w.client.base), ("established", "Theirs", w.server.node))

    def test_create_lost_201_then_peer_trash_is_handed_off_with_revision_1(self):
        w = self.drain_create(CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1",
                                              "peer trash", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base), ("handoff", CREATE["Node"](CREATE["Payload"]())))

    def test_create_head_with_another_content_type_reviews(self):
        payload = CREATE["Payload"]()
        head = CREATE["Node"](replace(payload, content_type="text/plain"), 2)
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="probing", local=payload, frozen=payload,
                                  detail=head, live=1)
        after = client.receive(CREATE["Message"]("rev", 1, CREATE["NOTE_ID"], CREATE["Node"](payload)))
        self.assertEqual((after.phase, after.result), ("review", Review("fields")))

    def test_create_404_after_412_is_handed_off_for_rekeying(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1",
                            "dispatch", "serve 2", "deliver 2", server=CREATE["Server"](reserved=True))
        self.assertEqual((w.client.phase, w.client.detail), ("handoff", "404"))

    def test_create_faulted_read_is_read_again(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1", "restart/timeout",
                            "dispatch", "serve 2", "deliver 2", "dispatch", "crash 3", "deliver 3", "dispatch")
        self.assertEqual(w.wire[-1].kind, "get")
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base), ("established", w.server.node))

    def test_create_401_keeps_the_create_frozen(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "denied 1", "deliver 1", "save B")
        self.assertEqual((w.client.phase, w.client.result, w.client.frozen.body), ("stalled", "401", "A"))
        w = self.drain_create(w)
        self.assertEqual((w.server.node.payload.body, w.client.local.body), ("A", "B"))

    def test_create_201_trusts_server_filled_props(self):
        after = self.created(CREATE["Payload"](kind="task"))
        self.assertEqual((after.phase, after.base.payload.props), ("established", (("status", "TODO"),)))

    def test_create_recovery_applies_known_prop_defaults(self):
        payload = CREATE["Payload"](kind="task")
        stored = replace(payload, props=(("status", "TODO"),))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1,
                                  doubtful=(payload,))
        remote = CREATE["Node"](stored, 3)
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertIsNone(after.base)  # past revision 1, nothing is adopted unread
        after, probe = after.issue()
        after = after.receive(CREATE["Message"]("rev", probe.token, CREATE["NOTE_ID"], CREATE["Node"](stored)))
        self.assertEqual((after.phase, after.base), ("established", remote))

    def test_create_reorder_during_flight_keeps_acknowledgment(self):
        payload = CREATE["Payload"](tags=("Server Future", "work"))
        client, request = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="queued", local=payload).issue()
        client = replace(client, local=replace(payload, tags=("work", "Server Future")))
        _, reply = CREATE["Server"]().handle(request)
        self.assertEqual(CREATE["upload_handoff"](client.receive(reply)).client.state, "clean")

    def test_create_reordered_tags_stay_clean_after_handoff(self):
        after = self.created(CREATE["Payload"](tags=("Server Future", "work")))
        after = replace(after, local=replace(after.local, tags=("work", "Server Future")))
        self.assertEqual(CREATE["upload_handoff"](after).client.state, "clean")


    # Slice 0c, the second review of round 2.
    def sent(self, w, model=None):
        """Every request kind that went on the wire, by token."""
        return [m.kind for m in w.wire if m.kind in ("put", "get", "getrev", "create")]

    def drain_counting(self, w):
        """drain, collecting every request it puts on the wire."""
        U, kinds, seen = UPLOAD, [], {m.token for m in w.wire}
        for _ in range(64):
            for m in w.wire:
                if m.token not in seen and m.kind in ("put", "get", "getrev"):
                    seen.add(m.token)
                    kinds.append(m.kind)
            c = w.client
            if w.wire:
                m = w.wire[0]
                event = ("serve " if m.kind in ("put", "get", "getrev") else "deliver ") + str(m.token)
            elif c.state == "pending":
                event = "dispatch"
            elif c.state in U["LIVE"]:
                event = "recover"
            elif c.state == "stalled":
                event = "resume"
            elif c.state == "merging":
                event = "apply"
            else:
                return w, kinds
            w = U["step"](w, event, U["DRAIN"])
        self.fail("the drain did not end")

    def test_upload_unprovable_review_carries_our_write_as_a_base(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer revert", "recover",
                            start=UPLOAD["World"](client=UPLOAD["Client"](tags=("Server Future",))))
        w = self.drain(w)
        candidate = getattr(w.client, "candidate", None)
        self.assertEqual((w.client.state, w.client.base.revision, getattr(candidate, "revision", None)),
                         ("review", 7, 8))

    def test_upload_412_means_not_ours_so_the_save_survives(self):
        w, two = UPLOAD["World"](), UPLOAD["Bounds"](peers=2)
        for event in ("save A", "dispatch", "peer A", "peer revert", "serve 1"):
            w = UPLOAD["step"](w, event, two)
        w = self.drain(w)
        self.assertEqual(self.ends(w), (("A", ("work",), "Note"), ("A", ("work",), "Note"), "clean"))

    def test_upload_plain_412_reads_only_the_head(self):
        w = UPLOAD["trace"]("save A", "dispatch", "peer retag", "serve 1", "deliver 1")
        w, kinds = self.drain_counting(w)
        self.assertEqual((kinds.count("getrev"), w.client.state, w.history[-1].tags), (0, "clean", ("office",)))

    def test_upload_moved_head_while_confirming_decides_without_reading_again(self):
        w, two = UPLOAD["World"](), UPLOAD["Bounds"](peers=2)
        for event in ("save A", "dispatch", "peer retag", "recover", "drop 1", "serve 2", "deliver 2",
                      "serve 3", "peer peer", "deliver 3", "serve 4", "deliver 4"):
            w = UPLOAD["step"](w, event, two)
        self.assertEqual((w.client.state, w.client.result, w.client.base.revision, w.wire),
                         ("review", Review("prose"), 7, ()))

    def test_upload_peer_title_equal_to_a_lost_attempt_survives(self):
        attempt = UPLOAD["Attempt"](1, "original", 7, ("work",), "Mine")
        head = UPLOAD["Version"](9, "original", ("work",), title="Mine")
        client = UPLOAD["Client"](attempt=attempt, phase="checking", token=1, sends=2, unresolved=True)
        after, probe = client.receive(UPLOAD["Message"]("read", 1, head))
        self.assertEqual((after.base, probe and probe.kind), (UPLOAD["INITIAL"], "getrev"))
        copy = UPLOAD["Version"](8, "original", ("office",))
        after, _ = after.receive(UPLOAD["Message"]("rev", probe.token, copy))
        self.assertEqual((after.base.revision, after.result.title), (7, "Mine"))

    def test_upload_kind_refusal_is_a_409(self):
        w = UPLOAD["trace"]("save kind", "dispatch", "serve 1", "deliver 1")
        self.assertEqual((w.client.state, w.client.error), ("refused", "409"))

    def test_upload_save_that_drops_the_tags_property_keeps_agreed_tags(self):
        w = self.drain(UPLOAD["trace"]("tags home", "dispatch", "tags omit"))
        self.assertEqual((w.history[-1].tags, w.client.tags, w.client.state, len(w.history)),
                         (("work-space",), None, "clean", 2))

    def test_upload_apply_keeps_an_omitted_tags_property_omitted(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover",
                            start=UPLOAD["World"](client=UPLOAD["Client"](tags=None)))
        w = self.drain(w)
        self.assertEqual((w.client.local, w.client.tags, w.client.state), ("peer", None, "clean"))

    def test_create_first_412_means_not_ours(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "deliver 1", "dispatch",
                            "serve 2", "deliver 2", server=CREATE["Server"](node=CREATE["Node"](CREATE["Payload"]())))
        self.assertEqual((w.client.phase, w.client.result, w.wire), ("review", Review("identity"), ()))

    def test_create_resume_after_412_reads_the_node(self):
        w = CREATE["trace"]("capture", "connect", "dispatch", "serve 1", "drop 1", "restart/timeout",
                            "dispatch", "serve 2", "deliver 2", "dispatch", "denied 3", "deliver 3",
                            "resume", "dispatch")
        self.assertEqual(w.wire[-1].kind, "get")

    def test_create_revision_1_under_another_parent_is_not_ours(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "drop 1",
                            "restart/timeout", "dispatch", "serve 2", "deliver 2", "dispatch", "serve 3",
                            "deliver 3", server=CREATE["Server"](node=CREATE["Node"](CREATE["Payload"]())))
        self.assertEqual((w.client.phase, w.client.result, w.client.base), ("review", Review("identity"), None))

    def test_create_revision_1_recovery_keeps_the_tag_correspondence(self):
        payload = CREATE["Payload"](tags=("Work Space",))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1,
                                  doubtful=(payload,))
        remote = CREATE["Node"](replace(payload, tags=("work-space",)))
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertEqual((after.phase, after.tag_ack), ("established", (("Work Space",), ("work-space",))))

    def test_create_revision_copy_has_no_parent(self):
        server = CREATE["Server"](node=CREATE["Node"](CREATE["Payload"](parent=CREATE["PROJECT_ID"]), 2),
                                  older=(CREATE["Node"](CREATE["Payload"](parent=CREATE["PROJECT_ID"])),))
        _, reply = server.handle(CREATE["Message"]("getrev", 1, CREATE["NOTE_ID"]))
        self.assertEqual((reply.data.payload.parent, reply.data.state), (None, "active"))

    def test_create_apply_keeps_an_omitted_tags_property_omitted(self):
        w = self.drain_create(CREATE["trace"]("capture untagged", "connect", "dispatch", "serve 1", "drop 1",
                                              "peer edit", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.local.body, w.client.local.tags), ("established", "peer", None))

    # Slice 0c, the review of round 3.
    def test_upload_restart_marks_a_frozen_attempt_unresolved(self):
        client, put = UPLOAD["Client"]().save("A").issue("put")
        client, get = client.receive(UPLOAD["Message"]("stale", put.token))
        self.assertEqual(getattr(client.recover()[0], "unresolved", None), True)

    def test_upload_crash_that_loses_a_resend_keeps_a_peer_revert(self):
        w = UPLOAD["trace"]("save A", "dispatch", "denied 1", "deliver 1", "resume", "serve 2", "deliver 2",
                            "crash", "serve 3", "peer revert")
        w = self.drain(w)
        self.assertEqual((w.history[-1].text, w.client.local, len(w.history)), ("original", "original", 3))

    def test_upload_dead_id_sends_nothing_whatever_is_saved(self):
        w = UPLOAD["trace"]("save A", "dispatch", "drop 1", "recover", "peer purge", "save B", "serve 2", "deliver 2")
        self.assertEqual((w.client.state, w.client.error), ("dead", "404"))
        self.assertNotIn("dispatch", dict(UPLOAD["edges"](w)))
        self.assertEqual(UPLOAD["step"](w, "save original").client.state, "dead")

    def test_upload_unprovable_record_keeps_the_agreed_base(self):
        w = UPLOAD["trace"]("tags future", "dispatch", "drop 1", "recover", "peer tags", "serve 2", "deliver 2",
                            "serve 3", "deliver 3")
        candidate = getattr(w.client, "candidate", None)
        self.assertEqual((w.client.state, w.client.result, w.client.base.revision, getattr(candidate, "revision", None)),
                         ("review", Review("unavailable"), 7, 8))

    def test_upload_apply_with_a_candidate_acts_only_on_a_merge_both_give(self):
        w = UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                            "deliver 2", "tags omit", "serve 3", "deliver 3")
        self.assertEqual((w.client.state, w.client.base.revision, w.client.candidate.revision), ("merging", 7, 8))
        w = UPLOAD["trace"]("tags future", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2",
                            "deliver 2", "tags omit", "serve 3", "deliver 3", "tags home", "apply")
        self.assertEqual((w.client.state, w.client.result, w.client.local, w.client.tags, len(w.history)),
                         ("review", Review("unavailable"), "original", ("Work Space",), 3))

    def test_upload_faulted_revision_read_reads_it_again(self):
        w = UPLOAD["trace"]("save A", "dispatch", "serve 1", "drop 1", "peer peer", "recover", "serve 2", "deliver 2",
                            "busy 3", "deliver 3")
        self.assertEqual([m.kind for m in w.wire], ["getrev"])

    def test_upload_resume_resets_the_count(self):
        w = UPLOAD["trace"]("save A", "dispatch", "busy 1", "deliver 1", "busy 2", "deliver 2",
                            "busy 3", "deliver 3", "busy 4", "deliver 4", "resume")
        self.assertEqual(w.client.sends, 1)

    def test_create_refused_child_still_recognises_its_own_node(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "deliver 2", "folder made", "serve 1", "deliver 1", "retry", "dispatch",
                            "serve 3", "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base), ("established", w.server.node))

    def test_create_refused_child_saved_again_still_recognises_its_own_node(self):
        w = CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "restart/timeout", "dispatch",
                            "serve 2", "deliver 2", "save B", "folder made", "serve 1", "dispatch",
                            "serve 3", "deliver 3", server=CREATE["Server"](parent_valid=False))
        w = self.drain_create(w)
        self.assertEqual((w.client.phase, w.client.base, w.client.local.body, w.server.node.payload.body),
                         ("established", w.server.node, "B", "A"))

    def test_create_404_for_an_id_never_in_use_sends_the_create(self):
        payload = CREATE["Payload"]()
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1)
        after = client.receive(CREATE["Message"]("404", 1, CREATE["NOTE_ID"]))
        self.assertEqual(after.phase, "creating")

    def test_create_unprovable_record_keeps_candidate_and_alternative(self):
        payload = CREATE["Payload"](tags=("Server Future",))
        client = CREATE["Client"](uid=CREATE["NOTE_ID"], phase="checking", local=payload, frozen=payload, live=1,
                                  doubtful=(payload,))
        remote = CREATE["Node"](replace(payload, tags=("server-future",)))
        after = client.receive(CREATE["Message"]("read", 1, CREATE["NOTE_ID"], remote))
        self.assertEqual((after.phase, after.result, after.base, getattr(after, "candidate", None)),
                         ("review", Review("unavailable"), None, remote))

    def test_create_child_handoff_carries_its_parent(self):
        w = self.drain_create(CREATE["trace"]("capture child", "connect", "parent ready", "dispatch", "serve 1",
                                              "drop 1", "peer trash", "restart/timeout"))
        self.assertEqual((w.client.phase, w.client.base.payload.parent), ("handoff", CREATE["PROJECT_ID"]))

if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so model assertions are enabled.")
    unittest.main()
