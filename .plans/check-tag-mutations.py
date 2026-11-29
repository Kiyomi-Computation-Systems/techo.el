"""Sabotage each named tag specification in a disposable copy, then restore.

Run directly with Python 3.10+. Optional --report PATH writes the evidence.
No mutation touches the source directory. Every test must have a listed mutant.
"""

import argparse
import ast
from dataclasses import dataclass
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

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
    mutation("recover-by-prose-only", "check-note-upload.py",
             'or self.attempt.canonical == msg.data.tags', 'or True',
             'upload_recovery_checks_tags', 'upload_unverified_recovery_does_not_infer_success'),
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
             'local=replace(c.local, tags=tags)', 'local=replace(c.local, tags=())',
             'create_tag_save_updates_local_content'),
    mutation("tag-save-retires-frozen-attempt", "check-note-upload.py",
             'generation=self.generation + 1, tag_ack=ack)',
             'generation=self.generation + 1, tag_ack=ack, attempt=None)',
             'upload_tag_save_keeps_frozen_attempt'),
    mutation("clean-invariant-not-just-prose", "check-note-upload.py",
             'and effective_tags(self.tags, self.base.tags, self.tag_ack) == self.base.tags',
             'and True', 'upload_clean_includes_tag_agreement'),
    mutation("create-recovers-by-prose-only", "check-note-create.py",
             '(msg.kind == "201" or tags == node.payload.tags)', 'True',
             'create_tag_only_collision_requires_review', 'create_unknown_recovery_requires_review'),
    mutation("create-compares-raw-tags", "check-note-create.py",
             'tags = preview(c.frozen.tags or ())', 'tags = c.frozen.tags or ()',
             'create_normalized_recovery_establishes'),
    mutation("create-distrusts-own-success", "check-note-create.py",
             '(msg.kind == "201" or tags == node.payload.tags)', '(tags == node.payload.tags)',
             'create_success_is_authoritative'),
    mutation("create-rebuilds-frozen-request", "check-note-create.py",
             'frozen = self.frozen or self.local', 'frozen = self.local', 'create_retry_freezes_original_tags'),
    mutation("handoff-overwrites-local-tags", "check-note-create.py",
             'tags=c.local.tags, generation=2', 'tags=c.base.payload.tags, generation=2',
             'create_handoff_keeps_later_tag_edit_pending'),
    mutation("handoff-loses-normalization-ack", "check-note-create.py",
             'base=base, tag_ack=c.tag_ack', 'base=base, tag_ack=None',
             'create_handoff_carries_normalization_ack'),
    mutation("create-retains-redundant-correspondence", "check-note-create.py",
             'and c.frozen.tags != node.payload.tags else None', 'and True else None',
             'create_canonical_tags_need_no_correspondence'),
    mutation("upload-retains-redundant-correspondence", "check-note-upload.py",
             'and self.attempt.tags != msg.data.tags else None', 'and True else None',
             'upload_canonical_tags_need_no_correspondence'),
    mutation("upload-rebuilds-frozen-attempt", "check-note-upload.py",
             'attempt = self.attempt or Attempt(', 'attempt = Attempt(', 'upload_retry_freezes_tags_and_preview'),
    mutation("upload-loses-frozen-preview", "check-note-upload.py",
             'object.__setattr__(self, "canonical", preview(self.tags))',
             'object.__setattr__(self, "canonical", None)', 'upload_retry_freezes_tags_and_preview'),
    mutation("ack-overwrites-newer-tags", "check-note-upload.py",
             'attempt=None, tag_ack=ack), None', 'attempt=None, tag_ack=ack, tags=self.attempt.tags), None',
             'upload_ack_keeps_newer_tag_edit_pending', 'upload_lost_reply_keeps_newer_clear_pending'),
    mutation("ack-retains-superseded-correspondence", "check-note-upload.py",
             'if self.tags != self.attempt.tags:', 'if False:', 'upload_ack_keeps_newer_tag_edit_pending'),
    mutation("upload-distrusts-own-success", "check-note-upload.py",
             'if msg.kind == "ok" or agrees:', 'if agrees:', 'upload_success_normalization_has_no_echo'),
    mutation("ack-not-durable", "check-note-upload.py",
             'attempt=None, tag_ack=ack), None', 'attempt=None, tag_ack=None), None',
             'upload_restart_retains_normalization_ack'),
    mutation("same-raw-save-loses-ack", "check-note-upload.py",
             'ack = self.tag_ack if tags == self.tags else None', 'ack = None',
             'saving_same_raw_tags_preserves_ack'),
    mutation("changed-raw-save-retains-ack", "check-note-upload.py",
             'ack = self.tag_ack if tags == self.tags else None', 'ack = self.tag_ack',
             'saving_new_raw_tags_retires_ack'),
    mutation("correspondence-matches-any-raw", "tag_model.py",
             'correspondence is not None and raw == correspondence[0]', 'correspondence is not None',
             'upload_old_correspondence_cannot_mask_new_tags'),
    mutation("canonical-write-ignores-generation", "check-note-upload.py",
             'generation == self.generation and self.tag_ack is not None', 'self.tag_ack is not None',
             'canonical_write_requires_current_generation'),
    mutation("canonical-write-ignores-raw", "check-note-upload.py",
             'and self.tags == self.tag_ack[0]', 'and True', 'canonical_write_requires_unchanged_raw_tags'),
    mutation("canonical-write-does-nothing", "check-note-upload.py",
             'return replace(self, tags=self.tag_ack[1], tag_ack=None)', 'return self',
             'canonical_write_finishes_without_upload'),
    mutation("empty-means-omitted", "tag_model.py",
             'if raw is None:\n        return previous', 'if not raw:\n        return previous',
             'upload_explicit_empty_clears_tags'),
    mutation("freeze-omission-as-empty", "check-note-upload.py",
             'self.base.revision, self.tags)', 'self.base.revision, self.tags or ())',
             'upload_freezes_omitted_field_presence'),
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
]

# Independently sabotage every row of the accepted membership truth table.
for bits in ("000", "001", "010", "011", "100", "101", "110", "111"):
    inputs = tuple(("work",) if bit == "1" else () for bit in bits)
    wrong = ("work",) if bits in ("000", "100", "101", "110") else ()
    MUTATIONS.append(mutation(
        "membership-" + bits, "tag_model.py", 'b, l, r = set(base), set(local), set(remote)',
        f'if (base, local, remote) == {inputs!r}:\n        return {wrong!r}\n'
        '    b, l, r = set(base), set(local), set(remote)', 'merge_membership_truth_table'))


def run(directory, test=None):
    args = [sys.executable, '-B', str(directory / 'check-tag-nodes.py')]
    if test:
        args += ['NodeTagTests.test_' + test, '-v']
    return subprocess.run(args, text=True, capture_output=True, timeout=20,
                          env=dict(os.environ, PYTHONDONTWRITEBYTECODE='1'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    tree = ast.parse((ROOT / 'check-tag-nodes.py').read_text())
    tests = {node.name[5:] for node in ast.walk(tree)
             if isinstance(node, ast.FunctionDef) and node.name.startswith('test_')}
    covered = {test for mutant in MUTATIONS for test in mutant.tests}
    if tests != covered:
        raise SystemExit(f'Mutation coverage differs: missing={tests-covered}; stale={covered-tests}')
    baseline = run(ROOT)
    if baseline.returncode:
        raise SystemExit('Baseline failed:\n' + baseline.stdout + baseline.stderr)
    rows = []
    with tempfile.TemporaryDirectory(prefix='techo-tag-mutations-') as scratch:
        directory = Path(scratch)
        for name in FILES:
            shutil.copy2(ROOT / name, directory / name)
        for mutant in MUTATIONS:
            path = directory / mutant.file
            original = path.read_text()
            if original.count(mutant.old) != 1:
                raise SystemExit(f'{mutant.name}: mutation no longer has exactly one target')
            path.write_text(original.replace(mutant.old, mutant.new, 1))
            for test in mutant.tests:
                result = run(directory, test)
                output = result.stdout + result.stderr
                named = f'FAIL: test_{test} ('
                if result.returncode == 0 or named not in output or '\nERROR:' in output:
                    raise SystemExit(f'{mutant.name} did not fail by the predicted assertion:\n{output}')
                if mutant.name.startswith('membership-'):
                    case = mutant.name[-3:]
                    if f"(case='{case}')" not in output:
                        raise SystemExit(f'{mutant.name}: wrong truth-table row failed:\n{output}')
                rows.append((mutant.name, mutant.file, test))
            path.write_text(original)
            for test in mutant.tests:
                restored = run(directory, test)
                if restored.returncode:
                    raise SystemExit('Restored test failed:\n' + restored.stdout + restored.stderr)
            print(f'PASS {mutant.name}: named failure, restored pass', flush=True)
    if args.report:
        lines = ['# Node tag mutation evidence', '',
                 'Each mutation ran in a disposable directory outside the repository.',
                 'The indicated unittest failed by name with an assertion failure, not',
                 'a syntax/import error; restoring the source made that test pass again.', '',
                 f'{len(MUTATIONS)} mutants; {len(rows)} mutant/test pairs; {len(tests)} named tests.', '',
                 '| Mutation | Source | Failing test (then restored pass) |', '|---|---|---|']
        lines += [f'| `{name}` | `{file}` | `test_{test}` |' for name, file, test in rows]
        args.report.write_text('\n'.join(lines) + '\n')
    print(f'{len(MUTATIONS)} mutants caught; {len(rows)} named failures and restored passes.')


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('Run without -O so model assertions are enabled.')
    main()
