"""Mutants of the tag model and the protocol models, each against the whole suite.

Run directly with Python 3.10+. Optional --report PATH writes the evidence.
See mutation_runner.py for what counts as killed.
"""

from dataclasses import dataclass
from pathlib import Path
import sys

from mutation_runner import Check, Mutant, Suite, main

ROOT = Path(__file__).resolve().parent
FILES = ("check-tag-nodes.py", "check-note-create.py", "check-note-upload.py", "tag_model.py",
         "check-incoming.py", "check-bootstrap.py")


@dataclass(frozen=True)
class Mutation:
    name: str
    file: str
    old: str
    new: str
    tests: tuple


def mutation(name, file, old, new, *tests):
    return Mutation(name, file, old, new, tests)


MUTATIONS = [
    mutation("incoming-acks-by-prose-only", "check-incoming.py",
             'if s.disk[i] == target.content:', 'if s.disk[i].text == target.content.text:',
             'incoming_tag_only_change_requires_property_write'),
    mutation("incoming-base-is-old-snapshot", "check-incoming.py",
             'updates["base"] = put(s.base, i, target)',
             'updates["base"] = put(s.base, i, current_node(i, target.snapshot))',
             'incoming_ack_carries_tags_without_own_snapshot'),
    mutation("incoming-invents-tag-snapshot", "check-incoming.py",
             'return Node(2, Content(f"node-{i}", ("office",)), 1)',
             'return Node(2, Content(f"node-{i}", ("office",)), 2)',
             'incoming_ack_carries_tags_without_own_snapshot'),
    mutation("incoming-forgets-original-base-tags", "check-incoming.py",
             'return Node(1, Content(f"node-{i}", ("work",)), 1)',
             'return Node(1, Content(f"node-{i}", ()), 1)',
             'incoming_prepared_target_keeps_agreed_base_pinned'),
    mutation("incoming-prepare-advances-base", "check-incoming.py",
             'replace(s, intent=put(s.intent, i, target),',
             'replace(s, base=put(s.base, i, target), intent=put(s.intent, i, target),',
             'incoming_prepared_target_keeps_agreed_base_pinned'),
    mutation("incoming-write-advances-base-before-ack", "check-incoming.py",
             'replace(s, disk=put(s.disk, i, target.content),',
             'replace(s, base=put(s.base, i, target), disk=put(s.disk, i, target.content),',
             'incoming_written_file_does_not_ack_base_early'),
    mutation("incoming-restart-loses-intent", "check-incoming.py",
             'yield "restart", replace(s, ready=(False,) * 3)',
             'yield "restart", replace(s, ready=(False,) * 3, intent=(None,) * 3)',
             'incoming_restart_preserves_tag_target'),
    mutation("incoming-ignores-local-tag-divergence", "check-incoming.py",
             'if s.review[i] or s.disk[i] != s.base[i].content:',
             'if s.review[i] or s.disk[i].text != s.base[i].content.text:',
             'incoming_saved_tag_divergence_keeps_review_inputs'),
    mutation("incoming-review-loses-full-node", "check-incoming.py",
             'updates["review_nodes"] = put(s.review_nodes, i, target)',
             'updates["review_nodes"] = put(s.review_nodes, i, None)',
             'incoming_saved_tag_divergence_keeps_review_inputs'),
    mutation("incoming-loses-local-tag-save", "check-incoming.py",
             'tagged = replace(s.disk[i], tags=("local",))', 'tagged = replace(s.disk[i], tags=())',
             'incoming_saved_tag_divergence_keeps_review_inputs'),
    mutation("bootstrap-drops-tags-on-download", "check-bootstrap.py",
             'copies[i] = head if head.state == "active" else Head(head.revision, head.state)',
             'copies[i] = replace(head, tags=()) if head.state == "active" else Head(head.revision, head.state)',
             'bootstrap_fetches_current_tags_not_snapshot', 'bootstrap_tag_download_survives_staged_restart'),
    mutation("bootstrap-reads-old-snapshot", "check-bootstrap.py",
             'head = dataset(s.seq)[i]',
             'head = dataset(s.seq)[i]\n    if head.snapshot is not None and head.snapshot != head.revision:\n'
             '        head = next(h for node, h in HISTORY if node == i and h.revision == head.snapshot)',
             'bootstrap_fetches_current_tags_not_snapshot'),
    mutation("bootstrap-body-advances-feed-cursor", "check-bootstrap.py",
             'return replace(c, copies=tuple(copies))',
             'return replace(c, copies=tuple(copies), cursor=s.seq + 1)',
             'bootstrap_fetches_current_tags_not_snapshot'),
    mutation("bootstrap-crash-commits-staged-tags", "check-bootstrap.py",
             'yield "crash", replace(s, staged=None)', 'yield "crash", replace(s, client=s.staged, staged=None)',
             'bootstrap_uncommitted_tag_target_is_discarded'),
    mutation("ignore-tags-in-clean", "check-note-upload.py",
             'and effective_tags(self.tags, self.base.tags, self.tag_ack) == self.base.tags',
             'and True', 'upload_tag_only_save_is_pending'),
    mutation("omission-clears-server-tags", "tag_model.py",
             'return previous', 'return ()', 'upload_omitted_tags_are_preserved'),
    mutation("create-stores-raw-tags", "check-note-create.py",
             'node = Node(replace(msg.data, tags=server_tags(msg.data.tags)))', 'node = Node(msg.data)',
             'create_response_normalizes_tags'),
    mutation("preview-keeps-duplicates", "tag_model.py",
             'return tuple(sorted(set(names)))', 'return tuple(sorted(names))', 'preview_compares_sets'),
    mutation("preview-reverses-order", "tag_model.py",
             'return tuple(sorted(set(names)))', 'return tuple(sorted(set(names), reverse=True))',
             'preview_compares_sets'),
    mutation("preview-guesses-unknown-identity", "tag_model.py",
             'if name == "Server Future":', 'if False:', 'preview_unknown_is_unverified'),
    mutation("create-inherits-an-unrelated-tag", "check-note-create.py",
             'tags=server_tags(msg.data.tags)', 'tags=server_tags(msg.data.tags, ("work",))',
             'create_omitted_tags_default_empty'),
    mutation("create-tag-save-is-lost", "check-note-create.py",
             'client=edit(c, tags=tags)', 'client=edit(c, tags=())',
             'create_tag_save_updates_local_content'),
    mutation("tag-save-retires-frozen-attempt", "check-note-upload.py",
             'generation=self.generation + 1, tag_ack=ack)',
             'generation=self.generation + 1, tag_ack=ack, attempt=None)',
             'upload_tag_save_keeps_frozen_attempt'),
    mutation("clean-invariant-not-just-prose", "check-note-upload.py",
             'and effective_tags(self.tags, self.base.tags, self.tag_ack) == self.base.tags',
             'and True', 'upload_clean_includes_tag_agreement'),
    mutation("handoff-overwrites-local-tags", "check-note-create.py",
             'tags=c.local.tags, title=c.local.title, generation=2',
             'tags=c.base.payload.tags, title=c.local.title, generation=2',
             'create_handoff_keeps_later_tag_edit_pending'),
    mutation("handoff-loses-normalization-ack", "check-note-create.py",
             'base=base, tag_ack=c.tag_ack', 'base=base, tag_ack=None',
             'create_handoff_carries_normalization_ack'),
    mutation("upload-loses-frozen-preview", "check-note-upload.py",
             'object.__setattr__(self, "canonical", preview(self.tags))',
             'object.__setattr__(self, "canonical", None)', 'upload_retry_freezes_tags_and_preview'),
    mutation("same-raw-save-loses-ack", "check-note-upload.py",
             'ack = self.tag_ack if same_raw(tags, self.tags) else None', 'ack = None',
             'saving_same_raw_tags_preserves_ack'),
    mutation("changed-raw-save-retains-ack", "check-note-upload.py",
             'ack = self.tag_ack if same_raw(tags, self.tags) else None', 'ack = self.tag_ack',
             'saving_new_raw_tags_retires_ack'),
    mutation("correspondence-matches-any-raw", "tag_model.py",
             'correspondence is not None and same_raw(raw, correspondence[0])', 'correspondence is not None',
             'upload_old_correspondence_cannot_mask_new_tags'),
    mutation("canonical-write-ignores-generation", "check-note-upload.py",
             'generation == self.generation and self.tag_ack is not None', 'self.tag_ack is not None',
             'canonical_write_requires_current_generation'),
    mutation("canonical-write-ignores-raw", "check-note-upload.py",
             'and same_raw(self.tags, self.tag_ack[0])', 'and True', 'canonical_write_requires_unchanged_raw_tags'),
    mutation("canonical-write-does-nothing", "check-note-upload.py",
             'return replace(self, tags=self.tag_ack[1], tag_ack=None)', 'return self',
             'canonical_write_finishes_without_upload'),
    mutation("empty-means-omitted", "tag_model.py",
             'if raw is None:\n        return previous', 'if not raw:\n        return previous',
             'upload_explicit_empty_clears_tags'),
    mutation("unknown-base-is-clean", "check-note-upload.py",
             'and self.base.tags is not None', 'and True', 'upload_unknown_base_is_not_clean'),
    mutation("merge-resurrects-deletions", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', 'b | (l - b) | (r - b)',
             'merge_removes_from_both_sides_and_keeps_additions'),
    mutation("merge-drops-local-additions", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l & r) | (r - b)',
             'merge_divergent_renames_keeps_both_names'),
    mutation("merge-keeps-duplicate-additions", "tag_model.py",
             'tuple(sorted((b & l & r) | (l - b) | (r - b)))', 'tuple(sorted(tuple(local) + tuple(remote)))',
             'merge_shared_addition_is_one_tag'),
    mutation("merge-refuses-fifty", "tag_model.py",
             'len(result) > 50', 'len(result) >= 50', 'merge_accepts_exactly_fifty'),
    mutation("merge-allows-fifty-one", "tag_model.py",
             'len(result) > 50', 'len(result) > 51', 'merge_over_fifty_requires_review'),
    mutation("reconcile-drops-local-prose", "tag_model.py",
             'elif remote.text == base.text or local.text == remote.text:\n        text = local.text',
             'elif remote.text == base.text or local.text == remote.text:\n        text = remote.text',
             'reconcile_local_prose_with_remote_rename'),
    mutation("reconcile-drops-remote-prose", "tag_model.py",
             'if local.text == base.text:\n        text = remote.text',
             'if local.text == base.text:\n        text = local.text', 'reconcile_remote_prose_with_local_tags'),
    mutation("reconcile-refuses-agreed-prose", "tag_model.py",
             'remote.text == base.text or local.text == remote.text', 'remote.text == base.text',
             'reconcile_matching_prose_edits_agree'),
    mutation("reconcile-overwrites-competing-prose", "tag_model.py",
             'return Review("prose")', 'return Content(local.text, remote.tags)',
             'reconcile_competing_prose_requires_review'),
    mutation("reconcile-accepts-unproved-tags", "tag_model.py",
             'return Review("normalization")', 'return Content(text, remote.tags)',
             'reconcile_unverified_tags_requires_review', 'reconcile_unknown_base_requires_review'),
    mutation("reconcile-forgets-acknowledged-spelling", "tag_model.py",
             'tags = effective_tags(local.tags, base.tags, correspondence)',
             'tags = effective_tags(local.tags, base.tags)',
             'reconcile_uses_acknowledged_raw_spelling'),
    mutation("omitted-local-tags-mean-clear", "tag_model.py",
             'if raw is None:\n        return base', 'if raw is None:\n        return ()',
             'reconcile_omitted_property_keeps_remote_tags'),
    mutation("reconcile-ignores-restored-tags", "tag_model.py",
             'return Content(text, merged)', 'return Content(text, base.tags)',
             'reconcile_restored_old_tag_is_remote_change'),
    mutation("reconcile-swallows-cap-review", "tag_model.py",
             'if isinstance(merged, Review):\n        return merged',
             'if isinstance(merged, Review):\n        return Content(text, remote.tags)',
             'reconcile_propagates_tag_cap_review'),
    # Careless edits of the membership merge itself; the truth table is not
    # special-cased, so each must differ from the accepted rule to be killed.
    mutation("merge-drops-remote-additions", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l & r) | (l - b)'),
    mutation("merge-drops-kept-tags", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(l - b) | (r - b)', 'merge_membership_truth_table'),
    mutation("merge-ignores-local-removals", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & r) | (l - b) | (r - b)'),
    mutation("merge-ignores-remote-removals", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l) | (l - b) | (r - b)'),
    mutation("merge-intersects-additions", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l & r) | (l - b) & (r - b)'),
    mutation("merge-shared-addition-cancels", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l & r) | (l - b) ^ (r - b)'),
    mutation("merge-ignores-base", "tag_model.py",
             'b, l, r = set(base), set(local), set(remote)', 'b, l, r = set(), set(local), set(remote)'),
    mutation("merge-local-removal-as-addition", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l & r) | (b - l) | (r - b)'),
    mutation("merge-remote-removal-as-addition", "tag_model.py",
             '(b & l & r) | (l - b) | (r - b)', '(b & l & r) | (l - b) | (b - r)'),
    mutation("merge-swaps-local-and-remote", "tag_model.py",
             'b, l, r = set(base), set(local), set(remote)', 'b, l, r = set(base), set(remote), set(local)'),
]


# The 2026-11-29 review's mutants, written without reading the tests. A name in
# SURVIVORS is one the suite does not catch: either the slice that will, or
# the proof that no input can tell it from the original.
REVIEW = (
    ('cap-on-input-union',
     'tag_model.py',
     'return Review("tag-cap") if len(result) > 50 else result',
     'return Review("tag-cap") if len(l | r) > 50 else result'),
    ('server-sorts-descending',
     'tag_model.py',
     'return tuple(sorted({oracle.get(name, name) for name in raw}))',
     'return tuple(sorted({oracle.get(name, name) for name in raw}, reverse=True))'),
    ('unverified-passes-raw-when-remote-unchanged',
     'tag_model.py',
     '    if tags == UNVERIFIED or base.tags is None:\n',
     '    if tags == UNVERIFIED and remote.tags == base.tags and base.tags is not None:\n        return Content(text, base.tags)\n    if tags == UNVERIFIED or base.tags is None:\n'),
    ('prose-review-loses-to-tag-review',
     'tag_model.py',
     '    else:\n        return Review("prose")\n',
     '    else:\n        text = None\n'),
)
SURVIVORS = {
    'merge-swaps-local-and-remote': 'equivalent: (b & l & r) | (l - b) | (r - b) and its cap are symmetric in l and r',
}


# A second blind set, from the 2026-11-30 review of slice 0b: written after the
# first set's specs existed, without reading them.
SECOND = (
    ('merge-flips-row-100-only',
     'tag_model.py',
     '(b & l & r) | (l - b) | (r - b)',
     '(b & l & r) | (l - b) | (r - b) | (b - l - r)'),
    ('server-keeps-duplicates',
     'tag_model.py',
     'return tuple(sorted({oracle.get(name, name) for name in raw}))',
     'return tuple(sorted([oracle.get(name, name) for name in raw]))'),
    ('server-insertion-order',
     'tag_model.py',
     'return tuple(sorted({oracle.get(name, name) for name in raw}))',
     'return tuple(dict.fromkeys(oracle.get(name, name) for name in raw))'),
    ('preview-unverified-only-when-first',
     'tag_model.py',
     'if name == "Server Future":',
     'if name == "Server Future" and not names:'),
    ('preview-unverified-only-after-first',
     'tag_model.py',
     'if name == "Server Future":',
     'if name == "Server Future" and names:'),
    ('preview-none-as-empty',
     'tag_model.py',
     '    if raw is None:\n        return None\n',
     '    if raw is None:\n        return ()\n'),
    ('reconcile-merges-raw-local',
     'tag_model.py',
     'merged = merge_tags(base.tags, tags, remote.tags)',
     'merged = merge_tags(base.tags, local.tags if local.tags is not None else tags, remote.tags)'),
)


# Slice 0c: mutants of the second outgoing protocol, written from the code
# (refusal classes, merge base, lifecycle and parent, tag sets, the budget,
# the decision), not from the specs that kill them.
OUTGOING = (
    ('upload-refusal-ignores-newer-save', 'check-note-upload.py',
     '        held = self.holds(self.attempt)\n', '        held = True\n'),
    ('upload-adopts-other-lifecycle', 'check-note-upload.py',
     '        if not self.same_life(head):\n            return self.record(phase="handoff"',
     '        if False:\n            return self.record(phase="handoff"'),
    ('upload-lifecycle-ignores-parent', 'check-note-upload.py',
     'return (version.state, version.parent) == (self.base.state, self.base.parent)',
     'return version.state == self.base.state'),
    ('upload-budget-off-by-one', 'check-note-upload.py',
     'if self.attempt is not None and self.sends >= ATTEMPT_BUDGET:',
     'if self.attempt is not None and self.sends > ATTEMPT_BUDGET:'),
    ('upload-merge-keeps-local', 'check-note-upload.py',
     '        if merged == Doc(kept.text, kept.tags, self.title):\n            return self.retire(phase="idle"',
     '        if True:\n            return self.retire(phase="idle"'),
    ('raw-tags-compare-order', 'tag_model.py',
     'return set(a) == set(b)', 'return tuple(a) == tuple(b)'),
    ('create-refuses-503', 'check-note-create.py',
     'REFUSED = ("400", "409", "413")', 'REFUSED = ("400", "409", "413", "503")'),
    ('create-budget-off-by-one', 'check-note-create.py',
     'if self.frozen is not None and self.sends >= ATTEMPT_BUDGET:',
     'if self.frozen is not None and self.sends > ATTEMPT_BUDGET:'),
)


# The read-only review of slice 0c's first version: its surviving mutants.
REVIEW2 = (
    ('upload-kept-against-base-tags', 'check-note-upload.py',
     'kept = Content(self.local, effective_tags(self.tags, head.tags, self.tag_ack))',
     'kept = Content(self.local, effective_tags(self.tags, self.base.tags, self.tag_ack))'),
    ('create-holds-compares-body-only', 'check-note-create.py',
     'return (replace(self.local, tags=None) == replace(payload, tags=None)',
     'return (self.local.body == payload.body'),
)


# Slice 0c, the second review: fresh mutants of the third version's logic,
# written from the code (omitted-tag agreement, faulted reads, the budget over
# reads, 401, handing off after the probe, the recorded true base, apply, the
# title, retry, revision 1 for create).
OUTGOING2 = (
    ('upload-reads-never-stall', 'check-note-upload.py',
     'if self.attempt is not None and self.sends >= ATTEMPT_BUDGET:',
     'if kind == "put" and self.attempt is not None and self.sends >= ATTEMPT_BUDGET:'),
    ('upload-apply-keeps-the-base', 'check-note-upload.py',
     'generation=self.generation + 1, base=head, conflict=None', 'generation=self.generation + 1, conflict=None'),
    ('upload-apply-ignores-a-newer-save', 'check-note-upload.py',
     'merged = merge(self.base, self.doc(), head, self.tag_ack)', 'merged = self.result'),
    ('upload-title-conflict-keeps-local', 'check-note-upload.py',
     '        return local\n    return None\n', '        return local\n    return local\n'),
    ('upload-holds-ignores-title', 'check-note-upload.py',
     'return (self.local == attempt.text and self.title == attempt.title',
     'return (self.local == attempt.text'),
    ('upload-retry-resends-the-refused-request', 'check-note-upload.py',
     'return replace(self, phase="idle", refused=None).issue("put")',
     'return replace(self, phase="idle", refused=None, attempt=self.refused).issue("put")'),
    ('create-apply-keeps-the-base', 'check-note-create.py',
     'local=local, base=head, detail=None', 'local=local, detail=None'),
)


# The read-only review of slice 0c's second version: its surviving mutants.
REVIEW3 = (
    ('upload-apply-writes-omitted-tags', 'check-note-upload.py',
     'tags = None if self.tags is None else merged.tags', 'tags = merged.tags'),
    ('create-apply-writes-omitted-tags', 'check-note-create.py',
     'tags = None if self.local.tags is None else merged.tags', 'tags = merged.tags'),
    ('upload-revision-reads-not-counted', 'check-note-upload.py',
     'self.sends + 1 if self.attempt else 1', 'self.sends + (kind != "getrev") if self.attempt else 1'),
)


# Slice 0c, the review of round 2: fresh mutants of round 3's logic, above all
# the record of whether a send may have landed.
OUTGOING3 = (
    ('upload-restart-keeps-it-resolved', 'check-note-upload.py',
     'unresolved=self.unresolved or self.attempt is not None', 'unresolved=self.unresolved'),
    ('upload-504-resolves-the-send', 'check-note-upload.py',
     'unresolved=self.unresolved or msg.kind in UNKNOWN', 'unresolved=self.unresolved'),
)


# The read-only review of slice 0c's third version: its surviving mutants.
REVIEW4 = (
    ('upload-faulted-read-reads-the-head', 'check-note-upload.py',
     'return self.issue(AGAIN[self.phase])', 'return self.issue("get")'),
)


# Slice 0c, the review of round 3: fresh mutants of round 4's logic.
OUTGOING4 = (
    ('create-refusal-forgets-given-up', 'check-note-create.py',
     'refused=self.frozen if held else None, error=code)',
     'refused=self.frozen if held else None, error=code, given_up=())'),
    ('upload-restart-marks-only-while-waiting', 'check-note-upload.py',
     'unresolved=self.unresolved or self.attempt is not None',
     'unresolved=self.unresolved or self.phase == "waiting"'),
)


# Slice 0c, round 5: the request ID. Mutants of the logic that replaced the
# probe, the candidate base and the doubtful creates (re-anchored where an
# earlier mutant's meaning survives), the server plan's variants V1 to V6,
# and fresh mutants of the new client logic.
U, C = 'check-note-upload.py', 'check-note-create.py'
ROUND5 = (
    ('recover-by-prose-only', U,
     '        return (version.text, version.title, version.tags) == (a.text, a.title, tags)',
     '        return (version.text, version.title) == (a.text, a.title)'),
    ('upload-title-not-compared', U,
     '        return (version.text, version.title, version.tags) == (a.text, a.title, tags)',
     '        return (version.text, version.tags) == (a.text, tags)'),
    ('upload-omitted-tags-agree-on-prose', U,
     '        tags = self.base.tags if a.tags is None else a.canonical',
     '        tags = version.tags if a.tags is None else a.canonical'),
    ('upload-retains-redundant-correspondence', U,
     'if a.tags is not None and a.tags != version.tags and same_raw(self.tags, a.tags):',
     'if a.tags is not None and same_raw(self.tags, a.tags):'),
    ('ack-retains-superseded-correspondence', U,
     'if a.tags is not None and a.tags != version.tags and same_raw(self.tags, a.tags):',
     'if a.tags is not None and a.tags != version.tags:'),
    ('ack-not-durable', U,
     'return self.retire(phase="idle", base=version, tag_ack=self.acknowledge(version), conflict=None,',
     'return self.retire(phase="idle", base=version, tag_ack=None, conflict=None,'),
    ('ack-overwrites-newer-tags', U,
     'return self.retire(phase="idle", base=version, tag_ack=self.acknowledge(version), conflict=None,',
     'return self.retire(phase="idle", base=version, tag_ack=self.acknowledge(version), conflict=None, tags=a.tags,'),
    ('upload-distrusts-own-success', U,
     '            return self.adopt(msg.data, True), None',
     '            return replace(self, outcome=None).issue("get")'),
    ('freeze-omission-as-empty', U,
     'attempt = Attempt(self.generation, self.local, self.base.revision, self.tags, self.title,',
     'attempt = Attempt(self.generation, self.local, self.base.revision, self.tags or (), self.title,'),
    ('upload-rebuilds-frozen-attempt', U,
     '                Message(kind, token, client.attempt))',
     '                Message(kind, token, replace(client.attempt, text=client.local)))'),
    ('upload-refuses-503', U, 'REFUSED = ("400", "409", "413")', 'REFUSED = ("400", "409", "413", "503")'),
    ('upload-reads-after-500', U,
     '        return replace(self, unresolved=self.unresolved or msg.kind in UNKNOWN).issue("put")',
     '        return replace(self, unresolved=self.unresolved or msg.kind in UNKNOWN).issue("get")'),
    ('upload-resume-keeps-count', U,
     'return replace(self, sends=0).issue(AGAIN[self.stage])', 'return self.issue(AGAIN[self.stage])'),
    ('upload-reviews-any-remote-change', U,
     '        return self.record(phase="merging", conflict=head, result=merged)',
     '        return self.record(phase="review", conflict=head, result=Review("prose"))'),
    ('upload-fetch-keeps-e-as-base', U,
     'return replace(self, base=ours, tag_ack=self.acknowledge(ours)).issue("get")',
     'return replace(self, tag_ack=self.acknowledge(ours)).issue("get")'),
    ('upload-base-is-the-bare-copy', U,
     'ours = self.base._replace(revision=copy.revision, text=copy.text, tags=copy.tags, title=copy.title)',
     'ours = copy'),
    ('upload-records-the-wrong-refusal', U,
     'error=code, conflict=None, outcome=(self.attempt.rid, None) if echo else None)',
     'error="400", conflict=None, outcome=(self.attempt.rid, None) if echo else None)'),
    ('upload-error-outlives-the-next-freeze', U,
     'client = replace(self, ids=ids, attempt=attempt, error=None, unresolved=False, outcome=None)',
     'client = replace(self, ids=ids, attempt=attempt, unresolved=False, outcome=None)'),
    ('upload-new-freeze-keeps-unresolved', U,
     'client = replace(self, ids=ids, attempt=attempt, error=None, unresolved=False, outcome=None)',
     'client = replace(self, ids=ids, attempt=attempt, error=None, outcome=None)'),
    ('upload-401-refuses', U,
     'return replace(self, phase="stalled", stage=self.phase, result="401"), None',
     'return self.refuse("401", msg.echo), None'),
    ('upload-412-leaves-it-unresolved', U,
     'return replace(self, outcome=(a.rid, None) if msg.echo else None).issue("get")',
     'return replace(self, outcome=(a.rid, None) if msg.echo else None, unresolved=True).issue("get")'),
    ('upload-resolved-sends-still-review', U,
     '        if self.outcome is not None or not self.unresolved:', '        if self.outcome is not None:'),
    ('upload-fallback-adopts-under-a-newer-save', U,
     'if self.holds(self.attempt) and self.agrees(head) and self.same_life(head):',
     'if self.agrees(head) and self.same_life(head):'),
    ('upload-fallback-adopts-other-lifecycle', U,
     'if self.holds(self.attempt) and self.agrees(head) and self.same_life(head):',
     'if self.holds(self.attempt) and self.agrees(head):'),
    ('upload-dead-id-is-only-refused', U,
     '        if msg.kind == "404":\n            # The node is gone', '        if False:\n            # The node is gone'),
    ('create-recovers-by-prose-only', C,
     'and preview(f.tags or ()) == node.payload.tags and node.revision == 1', 'and node.revision == 1'),
    ('create-compares-raw-tags', C,
     'and preview(f.tags or ()) == node.payload.tags and node.revision == 1',
     'and (f.tags or ()) == node.payload.tags and node.revision == 1'),
    ('create-adopts-past-revision-1', C,
     'and preview(f.tags or ()) == node.payload.tags and node.revision == 1',
     'and preview(f.tags or ()) == node.payload.tags'),
    ('create-title-not-compared', C,
     '(node.payload.body, node.payload.title) == (f.body, f.title)', 'node.payload.body == f.body'),
    ('create-revision-1-head-ignores-parent', C,
     'and (node.state, node.payload.parent) == ("active", f.parent))', 'and node.state == "active")'),
    ('create-distrusts-own-success', C,
     '            return c.establish(msg.data, True)', '            return replace(c, phase="checking")'),
    ('create-rebuilds-frozen-request', C,
     'return c, Message("create", token, self.uid, c.frozen, c.rid)',
     'return c, Message("create", token, self.uid, self.local, c.rid)'),
    ('create-retains-redundant-correspondence', C,
     'and f.tags is not None and f.tags != node.payload.tags:', 'and f.tags is not None:'),
    ('create-ack-compares-order', C,
     'if same_raw(self.local.tags, f.tags) and f.tags is not None',
     'if self.local.tags == f.tags and f.tags is not None'),
    ('create-reviews-instead-of-fetching', C,
     '            return replace(c, phase="fetching")\n        if msg.kind == "412":',
     '            return replace(c, phase="review", result=Review("prose"))\n        if msg.kind == "412":'),
    ('create-refuses-unknown-outcome', C,
     '        return replace(c, unresolved=c.unresolved or msg.kind in UNKNOWN)',
     '        return c.refuse(msg.kind, msg.echo)'),
    ('create-reviews-a-refusal', C,
     '            return c.refuse(msg.kind, msg.echo)\n        # 503',
     '            return replace(c, phase="review", result=Review("identity"))\n        # 503'),
    ('create-merges-on-the-head', C,
     '        merged = merge(doc(self.base.payload), doc(self.local), doc(head.payload), self.tag_ack)\n'
     '        if isinstance(merged, Review):\n            return replace(self, phase="review", result=merged)\n        kept',
     '        merged = merge(doc(head.payload), doc(self.local), doc(head.payload), self.tag_ack)\n'
     '        if isinstance(merged, Review):\n            return replace(self, phase="review", result=merged)\n        kept'),
    ('create-lifecycle-ignores-parent', C,
     '        if (head.state, head.payload.parent) != ("active", f.parent):', '        if head.state != "active":'),
    ('create-reviews-a-moved-node', C,
     '            return replace(self, phase="handoff")\n',
     '            return replace(self, phase="review", result=Review("lifecycle"))\n'),
    ('create-reviews-a-dead-id', C,
     '            # The node under our ID is gone: the ID is dead for everyone (0h).\n'
     '            return replace(self, phase="handoff", detail="404")',
     '            # The node under our ID is gone: the ID is dead for everyone (0h).\n'
     '            return replace(self, phase="review", detail="404")'),
    ('create-settle-skips-same-meta', C, '        if not self.same_meta(head.payload):', '        if False:'),
    ('create-401-refuses', C,
     'return replace(c, phase="stalled", stage=c.phase, result="401")', 'return c.refuse("401", msg.echo)'),
    ('create-faulted-read-sends-the-create', C,
     '            return self  # read again', '            return replace(self, phase="creating")'),
    ('create-412-leaves-it-unresolved', C,
     '            c = replace(c, outcome=(c.rid, None))\n',
     '            c = replace(c, outcome=(c.rid, None), unresolved=True)\n'),
    ('create-restart-keeps-it-resolved', C,
     'return replace(self, live=None, unresolved=self.unresolved or self.frozen is not None)',
     'return replace(self, live=None)'),
    ('create-resume-sends-the-create-again', C,
     'return replace(self, phase=self.stage, sends=0, result=None)',
     'return replace(self, phase="creating", sends=0, result=None)'),
    ('create-resume-keeps-count', C,
     'return replace(self, phase=self.stage, sends=0, result=None)',
     'return replace(self, phase=self.stage, result=None)'),
    ('create-base-keeps-the-copy-parent', C,
     'base = Node(replace(first.payload, parent=self.under), 1, "active")', 'base = Node(first.payload, 1, "active")'),
    ('create-new-freeze-keeps-unresolved', C,
     'unresolved=False, outcome=None, under=None)', 'outcome=None, under=None)'),
    # The server plan's variants (V7, links, does not apply to create and replace).
    ('v1-upload-lookup-after-the-precondition', U,
     'made = [r for rid, r in stamps if rid == a.rid] if modern else []',
     'made = [r for rid, r in stamps if rid == a.rid] if modern and a.expected == head.revision else []'),
    ('v1-create-lookup-after-the-precondition', C,
     'made = [r for rid, r in self.stamps if rid == msg.rid] if self.modern else []',
     'made = [r for rid, r in self.stamps if rid == msg.rid] if self.modern and not (self.node or self.reserved) else []'),
    ('v2-upload-trusts-a-412-without-the-echo', U,
     'return replace(self, outcome=(a.rid, None) if msg.echo else None).issue("get")',
     'return replace(self, outcome=(a.rid, None)).issue("get")'),
    ('v2-create-trusts-a-412-without-the-echo', C,
     '            if not msg.echo:\n                return replace(c, phase="checking")',
     '            if False:\n                return replace(c, phase="checking")'),
    ('v3-upload-412-without-the-echo', U,
     'return history, Message("stale", msg.token, None, modern)', 'return history, Message("stale", msg.token, None)'),
    ('v3-create-412-without-the-echo', C,
     'return self, replace(msg, kind="412", data=None, echo=echo)',
     'return self, replace(msg, kind="412", data=None, echo=False)'),
    ('v4-create-a-refusal-remembered', C,
     '        if msg.data.parent and not self.parent_valid:\n'
     '            return self, replace(msg, kind="409", data=None, echo=echo)',
     '        if msg.data.parent and not self.parent_valid or (msg.rid, 0) in self.stamps:\n'
     '            return replace(self, stamps=self.stamps | {(msg.rid, 0)}), replace(msg, kind="409", data=None, echo=echo)'),
    ('v5-create-sends-a-given-up-id-again', C,
     '        if self.phase in READS:\n            kind = READS[self.phase]',
     '        if self.phase == "looking":\n'
     '            return (replace(self, serial=token, live=token, sends=sends),\n'
     '                    Message("create", token, self.uid, self.frozen, self.given_up[0][0]))\n'
     '        if self.phase in READS:\n            kind = READS[self.phase]'),
    ('v6-upload-id-kept-on-no-change', U,
     '                    if w.modern:\n                        stamps |= {(msg.data.rid, history[-1].revision)}',
     '                    if False:\n                        stamps |= {(msg.data.rid, history[-1].revision)}'),
    ('v6-upload-id-kept-on-the-wrong-change', U,
     'stamps |= {(msg.data.rid, history[-1].revision)}', 'stamps |= {(msg.data.rid, history[-2].revision)}'),
    ('v6-create-id-kept-on-no-change', C,
     'stamps=self.stamps | ({(msg.rid, 1)} if self.modern else set()))', 'stamps=self.stamps)'),
    # Fresh mutants of the new client logic.
    ('upload-expects-the-next-revision', U,
     'attempt = Attempt(self.generation, self.local, self.base.revision, self.tags, self.title,',
     'attempt = Attempt(self.generation, self.local, self.base.revision + 1, self.tags, self.title,'),
    ('upload-replay-later-adopts-the-head', U,
     '            if node.revision == r:\n                return self.adopt(node._replace(text=a.text), True), None',
     '            if True:\n                return self.adopt(node._replace(text=a.text), True), None'),
    ('upload-replay-null-is-refused', U,
     'return self.retire(phase="dead", error="404", conflict=None, outcome=(a.rid, r)), None',
     'return self.refuse("409", True), None'),
    ('upload-final-412-reviews', U,
     'return replace(self, outcome=(a.rid, None) if msg.echo else None).issue("get")',
     'return self.record(phase="review", result=Review("unresolved")), None'),
    ('upload-fallback-merges-on-e', U,
     '        if self.outcome is not None or not self.unresolved:', '        if True:'),
    ('upload-new-freeze-reuses-the-id', U, 'rid=f"r{ids}")', 'rid="r1")'),
    ('upload-replay-belief-names-e', U,
     'return replace(self, outcome=(a.rid, r)).issue("getrev")',
     'return replace(self, outcome=(a.rid, a.expected)).issue("getrev")'),
    ('create-final-412-skips-the-given-up', C,
     '            if c.given_up:\n                return replace(c, phase="checking")',
     '            if False:\n                return replace(c, phase="checking")'),
    ('create-lookup-before-the-head-read', C,
     'return replace(c, phase="checking")  # rule 9', 'return replace(c, phase="looking")  # rule 9'),
    ('n1-create-earlier-unknown-request-judged-with-a-later-412', C,
     'c = replace(self, frozen=self.local, rid=f"c{self.ids + 1}", ids=self.ids + 1, error=None,',
     'c = replace(self, frozen=self.local, rid=f"c{self.ids + 1}", ids=self.ids + 1, error=None, given_up=(),'),
    ('upload-answer-hides-the-replay', U,
     'return {"status": status, "code": code, "replayed": msg.kind == "replay", "echo": msg.echo,',
     'return {"status": status, "code": code, "replayed": False, "echo": msg.echo,'),
    ('create-answer-hides-the-echo', C,
     'return {"status": status, "code": code, "replayed": msg.kind == "replay", "echo": msg.echo,',
     'return {"status": status, "code": code, "replayed": msg.kind == "replay", "echo": False,'),
    ('upload-reused-is-only-refused', U,
     'return self.retire(phase="stopped", error="request_id_reused", conflict=None), None',
     'return self.refuse("409", True), None'),
    ('upload-unechoed-404-is-never', U,
     'return self.retire(phase="dead", error="404", conflict=None), None\n        if msg.kind == "reused":',
     'return self.retire(phase="dead", error="404", conflict=None, outcome=(a.rid, None)), None\n'
     '        if msg.kind == "reused":'),
    ('create-replay-later-adopts-without-reading', C,
     '            if node.revision == r:\n                return c.establish(', '            if True:\n                return c.establish('),
    ('create-lookup-unknown-ends-the-search', C,
     '            if self.given_up[1:]:\n                return replace(self, given_up=self.given_up[1:])',
     '            if False:\n                return replace(self, given_up=self.given_up[1:])'),
    ('create-lookup-found-is-not-ours', C,
     '                c = self.landed(gid, parent)\n',
     '                return replace(self, given_up=(), phase="review", result=Review("identity"))\n'),
    ('create-refusal-gives-up-nothing', C, '        if echo and self.unresolved:', '        if False:'),
    ('create-new-freeze-reuses-the-id', C, 'rid=f"c{self.ids + 1}"', 'rid="c1"'),
    ('create-fallback-adopts-under-a-newer-save', C,
     'if self.unresolved and self.holds(self.frozen) and self.agrees(head):',
     'if self.unresolved and self.agrees(head):'),
    ('create-fallback-adopts-when-resolved', C,
     'if self.unresolved and self.holds(self.frozen) and self.agrees(head):',
     'if self.holds(self.frozen) and self.agrees(head):'),
    ('create-lookup-asks-the-current-id', C,
     'rid = self.given_up[0][0] if kind == "lookup" else None', 'rid = self.rid if kind == "lookup" else None'),
)


# Slice 0c: the runner fails a named spec that no mutant fails. These show the
# remaining outgoing specs can fail; each is a plain mistake in the same logic.
SHOWN = (
    ('create-server-forgets-prop-defaults', 'check-note-create.py',
     'members = dict(DEFAULTS.get(kind, ()))', 'members = {}'),
    ('create-preview-forgets-prop-defaults', 'check-note-create.py',
     'return tuple(sorted({**dict(DEFAULTS.get(kind, ())), **dict(props)}.items()))',
     'return tuple(sorted(dict(props).items()))'),
)


def script(name, timeout):
    return Check(name, 'script', (sys.executable, '-B', '{dir}/' + name), timeout=timeout)


SUITE = Suite(
    title='Node tag mutation evidence',
    intro=('Mutants of [tag_model.py](tag_model.py) and the protocol models against the named\n'
           'specifications in [check-tag-nodes.py](check-tag-nodes.py), then the four explorations. `check-incoming.py` and\n'
           '`check-bootstrap.py` are historical models of a superseded design; their mutants\n'
           'show those models are checked, not that the design is current.'),
    files=FILES,
    checks=(Check('check-tag-nodes.py', 'unittest', (sys.executable, '-B', '{dir}/check-tag-nodes.py'),
                  prefix='test_'),
            script('check-bootstrap.py', 60), script('check-incoming.py', 120),
            script('check-note-create.py', 900), script('check-note-upload.py', 900)),
    mutants=tuple(Mutant(m.name, m.file, m.old, m.new, m.tests) for m in MUTATIONS)
    + tuple(Mutant(*row) for row in REVIEW + SECOND + OUTGOING + SHOWN + REVIEW2 + OUTGOING2 + REVIEW3 + OUTGOING3 + REVIEW4 + OUTGOING4 + ROUND5),
    expected_survivors=SURVIVORS,
)

if __name__ == '__main__':
    main(SUITE)
