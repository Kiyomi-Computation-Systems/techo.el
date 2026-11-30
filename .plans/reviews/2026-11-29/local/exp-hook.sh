T=$(mktemp -d); export T
emacs -Q --batch -l ./probe-save-recovery.el --eval "(let ((db (techo-probe-open \"$T\"))) (techo-probe-init db) (techo-probe-write \"$T\" \"A\n\"))" 2>/dev/null
emacs -Q --batch --eval "(let ((db (sqlite-open \"$T/index.db\"))) (sqlite-execute db \"BEGIN IMMEDIATE\") (sleep-for 8))" &
sleep 2
emacs -Q --batch -l ./exp-hook.el </dev/null 2>&1 | grep '^H3'
wait
