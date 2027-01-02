"""Mutants of slice M5 A1's Techo directory, against its own ERT suite.

The suite is test/techo-tree-test.el, and nothing else: the tree's marker,
its lock against child Emacs processes, where the two directories may be, and
the file system under them. Mutants only for what guards a person's text
(decision P3): another account's marker refused, a marker that is there never
written again, one that cannot be read never taken as absent, the second
holder of the tree's lock refused, a data directory on a network refused.
"""

import os
from pathlib import Path

from mutation_runner import Check, Mutant, Suite, main

PLANS = Path(__file__).resolve().parent
ROOT = PLANS.parent
STORE, TREE = 'techo-store.el', 'techo-tree.el'
FILES = (STORE, TREE, 'test/techo-tree-test.el')
ERT = 'tree-ert'

MUTANTS = (
    # Another account's marker is refused.
    (TREE, 'accounts-that-differ-open', '      (if (equal ours trees)\n', '      (if t\n',
     'the-two-accounts-agree-or-nothing-opens'),
    (TREE, 'tree-account-not-named-to-a-login', "     (trees (list 'login-as trees))\n", '',
     'the-two-accounts-agree-or-nothing-opens'),
    (TREE, 'bound-to-another-account', "(if (equal named account) '(bound) (list 'other-account named))",
     "'(bound)", 'a-tree-is-bound-once'),
    # A marker that is there is never written again.
    (TREE, 'marker-replaced', '(add-name-to-file temp (techo-tree-marker-file tree) nil)',
     '(add-name-to-file temp (techo-tree-marker-file tree) t)', 'a-tree-is-bound-once'),
    (TREE, 'marker-looked-for-then-renamed', '(add-name-to-file temp (techo-tree-marker-file tree) nil)',
     "(progn (unless (eq (techo-tree-read-marker tree) 'no-marker)\n"
     "                             (signal 'file-already-exists nil))\n"
     '                           (add-name-to-file temp (concat temp "-2"))\n'
     '                           (rename-file (concat temp "-2") (techo-tree-marker-file tree) t))',
     'of-two-binders-one-wins'),
    # One that cannot be read, or names none, is not absent.
    (TREE, 'marker-not-found-by-file-exists-p', '((null (file-attributes file))', '((not (file-exists-p file))',
     'a-marker-is-read-strictly'),
    (TREE, 'unreadable-marker-is-none', "(error (list 'marker-invalid (list 'unreadable problem)))",
     "(error (ignore problem) 'no-marker)", 'a-marker-that-cannot-be-read-is-not-absent'),
    (TREE, 'torn-marker-is-none', "              '(marker-invalid text)))))\n", "              'no-marker))))\n",
     'a-marker-is-read-strictly'),
    (TREE, 'marker-with-more-text-is-read', '                     (equal text (techo-tree-marker-text id)))\n',
     '                     t)\n', 'a-marker-is-read-strictly'),
    # Finding 9: a tree whose volume is away.
    (TREE, 'tree-not-there-is-unmarked', "(if (file-directory-p tree) 'no-marker 'no-tree)", "'no-marker",
     'a-tree-that-is-not-there-is-not-unmarked'),
    (TREE, 'tree-not-there-is-bound', "(if (eq marker 'no-tree) 'no-tree 'bind-tree)", "'bind-tree",
     'a-tree-that-is-not-there-is-not-unmarked'),
    (TREE, 'invalid-marker-judged-absent', "((not (or trees (memq marker '(no-marker no-tree))))", '(nil',
     'an-account-that-cannot-be-told-opens-nothing'),
    (TREE, 'invalid-account-judged-absent', "((not (or ours (eq data 'no-scope)))", '(nil',
     'an-account-that-cannot-be-told-opens-nothing'),
    # The second holder of the tree's lock is refused. The lock's other rules are the scope's too, and
    # check-store-mutations.py's.
    (TREE, 'second-holder-let-in', "(if lock (list 'lock lock) (list 'held-elsewhere file))", "(list 'lock lock)",
     'a-tree-has-one-emacs-till-sigkill'),
    # The review's finding 5: opened by its name as configured, through a link, the lock file freed the lock.
    (TREE, 'lock-not-guarded-as-configured', '(expand-file-name techo-tree-lock-name tree)',
     '(expand-file-name techo-tree-lock-name (file-truename tree))',
     'the-lock-file-is-guarded-by-its-name-as-configured'),
    (TREE, 'replaced-lock-file-not-noticed', '(and (ignore-errors (techo-store-lock-in-place-p lock)) t)',
     '(and lock t)', 'a-replaced-lock-file-is-noticed'),
    # Finding 6: a lock that was released still said held.
    (STORE, 'closed-lock-held',
     '                  t)\n         (error nil))\n       (equal (techo-store-lock--identity lock)',
     '                  t)\n         (error t))\n       (equal (techo-store-lock--identity lock)',
     'a-lock-let-go-is-not-held'),
    (STORE, 'lock-let-go-by-the-rollback', '(techo-store--set-pragma conn "locking_mode" "exclusive")',
     '(when token (techo-store--set-pragma conn "locking_mode" "exclusive"))', 'a-tree-has-one-emacs-till-sigkill'),
    # A data directory on a network is refused.
    (TREE, 'network-data-directory-asked-about', "(if (eq place 'tree)", '(if t',
     'a-network-file-system-by-place'),
    (TREE, 'network-type-not-known', "((member type techo-tree-network-types)", "((memq type techo-tree-network-types)",
     'a-network-file-system-by-place'),
)

EMACS = os.environ.get('EMACS', 'emacs')
SUITE = Suite(
    title="Slice M5 A1's Techo directory: mutation evidence",
    intro=('Mutants of the Techo directory\'s rules, [techo-tree.el](../techo-tree.el), and of the lock\n'
           'they take from [techo-store.el](../techo-store.el), each run against their own ERT suite,\n'
           '[techo-tree-test.el](../test/techo-tree-test.el). Only what guards a person\'s text has a mutant:\n'
           'the marker, the lock, and the network refusal ([identity.md](identity.md)).'),
    files=FILES,
    checks=(Check(ERT, 'ert', (EMACS, '-Q', '--batch', '-l', '{dir}/test/techo-tree-test.el',
                               '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-tree-test-', timeout=300),),
    mutants=tuple(Mutant(name, path, old, new, (test,)) for path, name, old, new, test in MUTANTS),
    root=ROOT,
)

if __name__ == '__main__':
    main(SUITE)
