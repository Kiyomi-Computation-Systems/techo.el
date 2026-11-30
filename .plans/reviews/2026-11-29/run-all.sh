#!/bin/sh
# Rebuilds the reviewers' working copies under work/ (untracked) and reruns
# every review script, writing each one's output to output/.
#
#   scripts/guix-env sh .plans/reviews/2026-11-29/run-all.sh
#
# Run it from the repository root, inside the container: the scripts start
# `emacs` and `python3` by bare name. Nothing here needs the server.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
plans=$(CDPATH='' cd -- "$here/../.." && pwd)
root=$(CDPATH='' cd -- "$plans/.." && pwd)
work=$here/work
out=$here/output

rm -rf "$work"
mkdir -p "$work" "$out"
cp -R "$here/outgoing" "$here/incoming" "$here/local" "$here/tags" "$work/"

# incoming: the mutant scripts read the model and its cases beside them.
cp "$plans/feed_model.py" "$plans/check-feed-contract.py" "$work/incoming/"

# tags: py-mutants.py copies a py/ tree of the Python checks per mutant.
mkdir "$work/tags/py"
cp "$plans"/*.py "$work/tags/py/"

# local: the experiments load the prototypes from their own directory, and
# from variant directories that differ from them by one patch each.
protos="incoming-write.el check-incoming-writes.el org-tags.el probe-save-recovery.el probe-task-promotion.el probe-promotion-hooks.el"
for f in $protos; do cp "$plans/$f" "$work/local/"; done
for v in orig mut m1 m3 samefile nosync; do
  mkdir "$work/local/$v"
  for f in $protos; do cp "$plans/$f" "$work/local/$v/"; done
done
apply() {  # VARIANT FILE: rewrites FILE in VARIANT as variants/VARIANT.patch says
  "$PYTHON" - "$work/local/variants/$1.patch" "$work/local/$1/$2" <<'PY'
import sys
patch, target = sys.argv[1:]
text = open(target, encoding="utf8").read()
old, new, pairs = [], [], []
for line in open(patch, encoding="utf8").read().splitlines()[2:]:
    if line.startswith("@@"):
        if old or new:
            pairs.append(("\n".join(old), "\n".join(new)))
        old, new = [], []
    elif line.startswith("-"):
        old.append(line[1:])
    elif line.startswith("+"):
        new.append(line[1:])
    else:
        old.append(line[1:]); new.append(line[1:])
pairs.append(("\n".join(old), "\n".join(new)))
for a, b in pairs:
    assert text.count(a) == 1, (target, a)
    text = text.replace(a, b, 1)
open(target, "w", encoding="utf8").write(text)
PY
}
PYTHON=${PYTHON:-python3}
apply m1 incoming-write.el
apply m3 incoming-write.el
apply samefile probe-task-promotion.el
apply nosync probe-save-recovery.el

run() {  # NAME DIR COMMAND...: runs COMMAND in DIR, output to output/NAME.txt
  name=$1; dir=$2; shift 2
  printf '%s\n' "== $name"
  ( cd "$dir" && "$@" ) >"$out/$name.txt" 2>&1 </dev/null
  printf 'exit %s\n' "$?" >>"$out/$name.txt"
}
el() { emacs -Q --batch -l "./$1"; }
eval_file() {  # LOADS... -- FILE: evaluates FILE's one form after loading LOADS
  args=
  while [ "$1" != "--" ]; do args="$args -l $1"; shift; done
  # shellcheck disable=SC2086
  emacs -Q --batch $args --eval "$(cat "$2")"
}

# The four outgoing scripts are not rerun. They load the create and upload
# models as reviewed (commit c7bfbc8); M0 slice 0c replaced those models,
# and the scripts' traces are now named cases in check-tag-nodes.py
# (OutgoingTests). output/outgoing-*.txt is what they printed then.
for s in mutate traces mutant_traces; do
  run "incoming-$s" "$work/incoming" "$PYTHON" -B "$s.py"
done

run local-env "$work/local" el env.el
for s in archive crashlock inode inode2 live promo-dirty save save2 scan sql1 sql3; do
  run "local-$s" "$work/local" el "exp-$s.el"
done
run local-promo "$work/local" el exp-promo.el
run local-promo-same-file "$work/local" env MODE=same emacs -Q --batch -l ./exp-promo.el
for v in orig m1 m3; do
  run "local-mut-harm-$v" "$work/local" env VARIANT=$v emacs -Q --batch -l ./exp-mut-harm.el
done
run local-hook "$work/local" sh ./exp-hook.sh
run local-sql2 "$work/local" sh ./exp-sql2.sh
run local-mutate "$work/local" "$PYTHON" -B mutate.py
run local-nosync-save-recovery "$work/local/nosync" emacs -Q --batch \
  --eval '(setq write-region-inhibit-fsync t)' \
  -l ./probe-save-recovery.el -f techo-probe-save-recovery
run local-nosync-incoming-writes "$work/local/nosync" emacs -Q --batch \
  --eval '(setq write-region-inhibit-fsync t)' \
  -l ./check-incoming-writes.el -f ert-run-tests-batch-and-exit

for s in org-attack roundtrip emoji; do
  run "tags-$s" "$root" eval_file .plans/org-tags.el .plans/tag-normalize.el -- "$work/tags/$s.el"
done
for s in el-mutant el-mutant2; do
  run "tags-$s" "$root" eval_file .plans/check-org-tags.el -- "$work/tags/$s.el"
done
run tags-py-mutants "$work/tags" "$PYTHON" -B py-mutants.py

run staleness-links "$plans" "$PYTHON" -B "$here/staleness/links.py"

rm -rf "$work"
grep -L '^exit 0$' "$out"/*.txt | sed 's|.*/|non-zero exit: |'
