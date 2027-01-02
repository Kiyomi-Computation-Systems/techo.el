# Techo.el: checks for the Emacs client.
#
# On a Guix host, run every target through the pinned container, e.g.
# `scripts/guix-env make test`, except the ones marked (host).

# scripts/guix-env-enter exports both inside the container.
EMACS ?= emacs
PYTHON ?= python3

BATCH = $(EMACS) -Q --batch
PLANS = .plans

# The make target to name in a missing-tool hint (scripts/require-tools):
# what the user typed, $(MAKECMDGOALS), or, when that is empty, the
# recipe's own target, $@.
GOAL = $(strip $(if $(MAKECMDGOALS),$(MAKECMDGOALS),$@))

# One physical line: check-help reads it with awk, and fails if it ends in
# a backslash.
.PHONY: help check-help check-guix check-guix-inside test check-prototypes checkdoc machine-traces machine-tables check-models check-probes probe-responsiveness check-frozen-mutations check-frozen-sites mutation-records check-records check-tag-normalization check-server check-e2e check-login-host check-e2e-kills check-e2e-breakages renumber-citations check-slice check-canary dist check-version check-install

.DEFAULT_GOAL := help

# The name column is as wide as the longest target's name.
help: ## Show this help message
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z0-9_.-]+:.*?## / \
	  { n++; name[n] = $$1; text[n] = $$2; if (length($$1) > width) width = length($$1) } \
	  END { format = "  \033[36m%-" width "s\033[0m %s\n"; \
	        for (i = 1; i <= n; i++) printf format, name[i], text[i] }' $(MAKEFILE_LIST)

# Reads what `make help` prints, colour codes stripped, so it checks the
# listing itself. Both directions: every .PHONY target is listed, and every
# listed target is in .PHONY. A listed target left out of .PHONY silently
# stops running once a file of its name exists.
check-help: ## Fail unless `make help` lists exactly the .PHONY targets
	@status=0; \
	if grep -qE '^\.PHONY:.*\\$$' Makefile; then \
	  echo "check-help: the .PHONY line ends in a backslash; keep it on one line" >&2; \
	  status=1; \
	fi; \
	help=$$($(MAKE) --no-print-directory help) || { \
	  echo "check-help: make help failed" >&2; \
	  exit 1; \
	}; \
	esc=$$(printf '\033'); \
	listed=$$(printf '%s\n' "$$help" | sed "s/$$esc\[[0-9;]*m//g" | awk '{ print $$1 }'); \
	phony=$$(awk '/^\.PHONY:/ { $$1 = ""; print }' Makefile); \
	for t in $$phony; do \
	  printf '%s\n' $$listed | grep -qxF "$$t" || { \
	    echo "check-help: make help does not list .PHONY target '$$t'; give it a '## ' description on its target line" >&2; \
	    status=1; \
	  }; \
	done; \
	for t in $$listed; do \
	  printf '%s\n' $$phony | grep -qxF "$$t" || { \
	    echo "check-help: make help lists '$$t', which is not in .PHONY" >&2; \
	    status=1; \
	  }; \
	done; \
	exit $$status

check-guix: ## (host) Test scripts/guix-env on the host, then the toolchain inside the container
	@scripts/require-tools "$(GOAL)" guix
	@sh tests/guix-env-launcher.sh
	@scripts/guix-env make check-guix-inside

check-guix-inside: ## (inside the container) Assert the pinned toolchain, isolation and loopback-only network
	@EMACS='$(EMACS)' PYTHON='$(PYTHON)' sh scripts/guix-env-selftest

# The checks below are the plan-stage models and prototypes under .plans/;
# .plans/README.md says what each one covers. Production ERT suites join
# `test` as their modules are introduced: techo-machine.el's tables replay
# the traces the models export to test/traces/ (.plans/machines.md); the
# shell's suites (.plans/one-note.md) use a fake transport and a loopback
# server written in Emacs, no Techo server.

test: ## Run the named protocol and incoming cases, check the machine traces and tables, and run every ERT suite
	@scripts/require-tools "$(GOAL)" $(EMACS) $(PYTHON)
	$(PYTHON) -B $(PLANS)/machine_traces.py --check test/traces
	$(PYTHON) -B $(PLANS)/machine_tables.py --check
	$(PYTHON) -B $(PLANS)/check-tag-nodes.py
	$(PYTHON) -B $(PLANS)/check-operations-specs.py
	$(PYTHON) -B $(PLANS)/check-tag-bulk-specs.py
	$(PYTHON) -B $(PLANS)/check-feed-contract.py
	$(PYTHON) -B $(PLANS)/check-mutation-runner.py
	$(PYTHON) -B $(PLANS)/check-model-output.py
	$(PYTHON) -B $(PLANS)/check-record-rules.py
	$(PYTHON) -B $(PLANS)/check-run-together.py
	$(PYTHON) -B test/check-kill-sample.py
	$(BATCH) -l test/techo-machine-test.el -l test/techo-tags-test.el -l test/techo-pieces-test.el -l test/techo-outside-test.el -l test/techo-tree-test.el -l test/techo-scan-test.el -l test/techo-note-test.el -l test/techo-http-test.el -l test/techo-sync-test.el -l test/techo-sync-trace-test.el -l test/techo-create-trace-test.el -l test/techo-upload-trace-test.el -l test/techo-feed-trace-test.el -l test/techo-store-test.el -l test/techo-queue-test.el -l test/techo-queue-trace-test.el -f ert-run-tests-batch-and-exit

# The M0 prototypes' own specs, out of the gates since 2026-12-19
# (.plans/README.md, "What gates a merge"): the canary runs them.
check-prototypes: ## Run the M0 prototypes' ERT specs (tags, incoming writes, local boundary, body contract, identity)
	@scripts/require-tools "$(GOAL)" $(EMACS)
	$(BATCH) -l $(PLANS)/check-org-tags.el -l $(PLANS)/check-incoming-writes.el -l $(PLANS)/check-local-boundary.el -l $(PLANS)/check-body-contract.el -l $(PLANS)/check-identity.el -f ert-run-tests-batch-and-exit

checkdoc: ## Fail on any checkdoc complaint in the package's Elisp, then byte-compile it with warnings as errors
	@scripts/require-tools "$(GOAL)" $(EMACS)
	$(BATCH) -L . -l test/techo-lint.el -f techo-lint-batch techo-machine.el techo-queue.el techo-store.el techo-http.el techo-note.el techo-tags.el techo-pieces.el techo-outside.el techo-tree.el techo-scan.el techo-sync.el techo.el test/techo-machine-test.el test/techo-tags-test.el test/techo-pieces-test.el test/techo-outside-test.el test/techo-tree-test.el test/techo-scan-test.el test/techo-note-test.el test/techo-http-test.el test/techo-sync-test.el test/techo-sync-trace-test.el test/techo-create-trace-test.el test/techo-upload-trace-test.el test/techo-feed-trace-test.el test/techo-store-test.el test/techo-queue-test.el test/techo-queue-trace-test.el test/techo-e2e.el test/techo-lint.el scripts/release.el scripts/check-install.el

# What the tarball ships, by name: dist fails on any other techo*.el at
# the root.  A checkout that package-vc installed from also holds the two
# generated ones, which are not sources.
PACKAGE_EL = techo.el techo-http.el techo-machine.el techo-note.el techo-outside.el techo-pieces.el techo-queue.el techo-scan.el techo-store.el techo-sync.el techo-tags.el techo-tree.el
STRAY_EL = $(filter-out $(PACKAGE_EL) %-pkg.el %-autoloads.el,$(wildcard techo*.el))
VERSION = $(shell sed -n 's/^;; Version: *//p' techo.el)
PKG = techo-$(VERSION)
DIST = build/dist
TARBALL = $(DIST)/$(PKG).tar

dist: ## Build the package's tarball, build/dist/techo-VERSION.tar
	@scripts/require-tools "$(GOAL)" $(EMACS) $(PYTHON)
	@test -z "$(STRAY_EL)" || { echo "dist: not in the Makefile's PACKAGE_EL: $(STRAY_EL)" >&2; exit 1; }
	rm -rf $(DIST)
	mkdir -p $(DIST)/$(PKG)/docs
	cp $(PACKAGE_EL) LICENSE README.org CHANGELOG.md $(DIST)/$(PKG)/
	cp docs/*.md $(DIST)/$(PKG)/docs/
	$(BATCH) -l scripts/release.el -f techo-release-write-pkg $(DIST)/$(PKG)
	cd $(DIST) && $(PYTHON) -B $(CURDIR)/scripts/make-tar.py $(PKG).tar $(PKG)

check-version: dist ## Fail unless the headers, techo-pkg.el and the tarball's name agree on one version
	$(BATCH) -l scripts/release.el -f techo-release-check-version $(TARBALL) $(PACKAGE_EL)

# Runs in CI and at a milestone's exit, not in check-slice.
check-install: dist ## Install the tarball and a checkout into empty HOMEs under build/, and load both
	EMACS='$(EMACS)' sh scripts/check-install $(TARBALL)

# Writes the files `test` and `check-models` hold the models to: the named
# traces (seconds) and the explored keys (minutes, the three machines side by
# side). Run it when a model changes, then `make machine-tables`, until
# `make test` passes.
machine-traces: ## Export the create, upload and queue models' named traces and explored keys, their sync's, and the incoming core's feed calls, to test/traces/
	@scripts/require-tools "$(GOAL)" $(PYTHON)
	$(PYTHON) -B $(PLANS)/machine_traces.py test/traces

# Rewrites the tables in techo-machine.el, between its generated-section
# lines, from the files machine-traces writes (in under a second).
machine-tables: ## Generate techo-machine.el's four tables from test/traces/
	@scripts/require-tools "$(GOAL)" $(PYTHON)
	$(PYTHON) -B $(PLANS)/machine_tables.py

# Side by side (run_together.py; TECHO_JOBS sets how many at once). Each
# exploration's output is kept for check-records (model_output.py), which
# reuses it until one of that model's own sources changes.
check-models: ## Run the bounded protocol and incoming state explorations, side by side, and check the machines' explored keys
	@scripts/require-tools "$(GOAL)" $(PYTHON)
	$(PYTHON) -B $(PLANS)/run_together.py \
	  'model_output.py check-tag-bulk.py' \
	  'model_output.py check-feed.py' \
	  'model_output.py check-operations.py' \
	  'model_output.py check-note-create.py' \
	  'model_output.py check-note-upload.py' \
	  'model_output.py check-incoming.py' \
	  'model_output.py check-bootstrap.py' \
	  check-request-traces.py \
	  'machine_traces.py --check-explored test/traces create' \
	  'machine_traces.py --check-explored test/traces upload' \
	  'machine_traces.py --check-explored test/traces queue'

check-probes: ## Run the local-save, promotion, owner-lock and store probes, which kill child Emacs processes, and time the scan and the production code
	@scripts/require-tools "$(GOAL)" $(EMACS)
	$(BATCH) -l $(PLANS)/probe-save-recovery.el -f techo-probe-save-recovery
	$(BATCH) -l $(PLANS)/probe-task-promotion.el -f techo-probe-task-promotion
	$(BATCH) -l $(PLANS)/probe-promotion-hooks.el -f techo-probe-promotion-hooks
	$(BATCH) -l $(PLANS)/probe-owner-lock.el -f techo-probe-owner-lock
	$(BATCH) -l $(PLANS)/probe-scan-budget.el -f techo-probe-scan-budget
	$(BATCH) -l $(PLANS)/probe-store-kill.el -f techo-probe-store-kill
	$(MAKE) --no-print-directory probe-responsiveness

# In check-probes, so in the canary, and in no gate: it measures time, and
# jobs that share the machine change that.  It fails on no figure yet.
probe-responsiveness: ## Print what production blocks Emacs for with 200 and 2,000 Notes, a line per row over 50 ms; TECHO_PROBE_SIZES="200 2000"
	@scripts/require-tools "$(GOAL)" $(EMACS)
	$(BATCH) -l $(PLANS)/probe-responsiveness.el -f techo-probe-responsiveness

# The suites of the M0 prototypes and of the models, each mutant against
# its whole suite (.plans/mutation_runner.py): out of the gates, run by
# the canary. The production suites (shell, store, queue, tree, scan) run quick, in
# check-slice; a whole run of one is `make mutation-records`, and no gate.
# The suites that run ERT go first, one after another: some of their
# specifications measure time, and a loaded machine fails them, which
# would read as a kill. The model suites then run side by side. Each
# suite runs TECHO_JOBS mutants at once (6 unless set).
# The frozen suites: the prototypes' and the models' mutants.  FROZEN_ALONE
# run one after another, FROZEN_TOGETHER five at once.  check-slice checks
# each mutant's site in both lists, and runs none.
FROZEN_ALONE = identity body-contract incoming-write org-tag local-boundary
FROZEN_TOGETHER = tag tag-bulk feed operations machine

check-frozen-mutations: ## Run the prototypes' and the models' mutants against their whole suites, in scratch copies
	@scripts/require-tools "$(GOAL)" $(EMACS) $(PYTHON)
	$(PYTHON) -B $(PLANS)/check-runner-mutations.py
	TECHO_JOBS=$${TECHO_JOBS:-6} $(PYTHON) -B $(PLANS)/run_together.py --jobs 1 \
	  $(foreach s,$(FROZEN_ALONE),check-$(s)-mutations.py)
	TECHO_JOBS=$${TECHO_JOBS:-6} $(PYTHON) -B $(PLANS)/run_together.py --jobs 5 \
	  $(foreach s,$(FROZEN_TOGETHER),check-$(s)-mutations.py)

mutation-records: ## Rerun every mutant against its whole suite (hours; no gate) and rewrite the mutation records under .plans/
	@scripts/require-tools "$(GOAL)" $(EMACS) $(PYTHON)
	TECHO_JOBS=$${TECHO_JOBS:-6} $(PYTHON) -B $(PLANS)/run_together.py --jobs 1 \
	  'check-identity-mutations.py --report $(PLANS)/identity-mutations.md' \
	  'check-body-contract-mutations.py --report $(PLANS)/body-contract-mutations.md' \
	  'check-incoming-write-mutations.py --report $(PLANS)/incoming-write-mutations.md' \
	  'check-org-tag-mutations.py --report $(PLANS)/org-tag-mutations.md' \
	  'check-local-boundary-mutations.py --report $(PLANS)/local-boundary-mutations.md' \
	  'check-shell-mutations.py --report $(PLANS)/shell-mutations.md' \
	  'check-store-mutations.py --report $(PLANS)/store-mutations.md' \
	  'check-queue-mutations.py --report $(PLANS)/queue-mutations.md' \
	  'check-tree-mutations.py --report $(PLANS)/tree-mutations.md' \
	  'check-scan-mutations.py --report $(PLANS)/scan-mutations.md'
	TECHO_JOBS=$${TECHO_JOBS:-6} $(PYTHON) -B $(PLANS)/run_together.py --jobs 5 \
	  'check-tag-mutations.py --report $(PLANS)/tag-model-mutations.md' \
	  'check-tag-bulk-mutations.py --report $(PLANS)/tag-bulk-mutations.md' \
	  'check-feed-mutations.py --report $(PLANS)/feed-contract-mutations.md' \
	  'check-operations-mutations.py --report $(PLANS)/operations-mutations.md' \
	  'check-machine-mutations.py --report $(PLANS)/machine-mutations.md'

# MODELS=1 also holds each state and transition count a record quotes to
# what the explorations print (the canary's; check-models runs first).
check-records: ## Fail if a plan record contradicts the server pin or the container's versions; MODELS=1 adds the models' counts
	@scripts/require-tools "$(GOAL)" $(PYTHON)
	$(PYTHON) -B $(PLANS)/check-records.py $(if $(MODELS),,--no-models)

# Need git and the sibling ../techo checkout with its dependencies built,
# so they cannot run in the container. scripts/server-env puts both pinned
# toolchains on PATH instead.
check-tag-normalization: ## (host) Hold tag-normalize.el to the server's own tag library (tags.sls, chars.sls) at the pin
	@scripts/require-tools "$(GOAL)" guix git
	scripts/server-env python3 -B $(PLANS)/check-tag-normalization.py > /dev/null

check-server: check-tag-normalization ## (host) Run both probes against a real Techo server at the pin in .plans/server_pin.py
	@scripts/require-tools "$(GOAL)" guix git
	scripts/server-env python3 -B $(PLANS)/check-incoming-http.py

# When the pin moves: each `file:line` citation of the server is found again
# at the pin and rewritten where its text is unchanged; one whose text
# changed is printed for a person. It tests itself first.
renumber-citations: ## (host) Renumber the records' server citations from commit FROM to the pin; APPLY=1 writes
	@scripts/require-tools "$(GOAL)" guix git
	@test -n "$(FROM)" || { echo "renumber-citations: give FROM=<the commit the citations are at now>" >&2; exit 2; }
	scripts/server-env python3 -B $(PLANS)/renumber-citations.py --self-test
	scripts/server-env python3 -B $(PLANS)/renumber-citations.py --from $(FROM) $(if $(APPLY),--apply)

# A disposable server at the pin (temporary database, account and port),
# then Emacs in batch through test/techo-e2e.el: once with url.el, and once
# with curl when the host has it (.plans/one-note.md).
# TRANSPORT picks the transports, as --transport takes them: `both' unless
# set; a slice runs `url', the transport the client uses unless told.
# E2E_PREFIX=/techo serves the server under that base path, as a reverse
# proxy does: Emacs is given the proxy's URL with it, and the proxy refuses
# any request outside it and strips it from the rest (--prefix).
TRANSPORT ?= both
E2E_PREFIX ?=
check-e2e: ## (host) One Note round trip, every stop and the measurements, against a real Techo server at the pin; TRANSPORT=url|curl|both (default both), E2E_PREFIX=/techo under a base path
	@scripts/require-tools "$(GOAL)" guix git
	scripts/server-env python3 -B test/check-e2e.py --transport $(TRANSPORT)$(if $(E2E_PREFIX), --prefix $(E2E_PREFIX))

# For k = 1, 2, ...: the round trip killed with SIGKILL right after its k-th
# kill point (a commit that writes, or a worker's write of a Note file), then
# finished by a second Emacs on the same store and files. Four trips: slice
# 0k's, the local trash's, the merge trip's, whose end checks the order of
# the writes in the proxy's node log, and the tags trip's (slice M4a2). A PUT's or a move's applied answer, before
# the client takes it, is a kill point too. KILL_TRIPS picks the trips, as --trip takes
# them: `all' unless set; a slice runs `both', the two shorter ones, with
# TRANSPORT=url.
# KILL_SAMPLE=N runs every Nth kill point of a trip only, from point
# KILL_OFFSET + 1 (at random from 0 to N - 1 for each trip unless set); each
# trip's lines name both, so a failing sample is run again with the same
# values. An N past a sampled trip's points is refused.
# KILL_SAMPLED=merge samples the merge trip alone, the others run whole; `all'
# unless set (slice M3c7: the merge trip has grown past 100 points).
# The container's Emacs is 30.2. Emacs 31 changed how a missing auth-source
# file is treated (.plans/traps.md), and a first login saved no key there
# until slice M4b7. A few seconds.
check-login-host: ## (host) The login and data-directory specs on the host's own Emacs, which must be 31 or later
	@scripts/require-tools "$(GOAL)" $(EMACS)
	$(BATCH) -L . -L test -l test/techo-sync-test.el --eval '(progn (when (< emacs-major-version 31) (message "check-login-host: this Emacs is %s; it must be 31 or later" emacs-version) (kill-emacs 2)) (ert-run-tests-batch-and-exit "login\\|info-json\\|data-dir"))'

KILL_TRIPS ?= all
KILL_SAMPLE ?= 1
KILL_OFFSET ?=
KILL_SAMPLED ?= all
check-e2e-kills: ## (host) Kill the round trip after each of its commits and file writes in turn, against a real Techo server, and check that each finishes right; KILL_TRIPS=0k|trash|merge|tags|both|all (default all), KILL_SAMPLE=N every Nth point from KILL_OFFSET+1, KILL_SAMPLED=merge|all
	@scripts/require-tools "$(GOAL)" guix git
	scripts/server-env python3 -B test/check-e2e.py --kills --trip $(KILL_TRIPS) --transport $(TRANSPORT) \
	  --sample $(KILL_SAMPLE) $(if $(KILL_OFFSET),--offset $(KILL_OFFSET)) --sampled $(KILL_SAMPLED)

# Each deliberate breakage of the shell must fail check-e2e: seventy minutes
# whole at M3d9, forty-eight of them the baseline; twenty-four with BASELINE=0.
# MERGE_TRIP=0 leaves out the merge trip's kill sweep and the breakages only
# it can catch, as a slice runs them; the default keeps everything.
# BASELINE=0 skips the unbroken run: for a milestone's exit, whose own round
# trips and kill trips have just passed on the same tree.
MERGE_TRIP ?= 1
BASELINE ?= 1
check-e2e-breakages: ## (host) Break the shell on purpose, once per breakage, and fail unless check-e2e catches each; MERGE_TRIP=0 leaves out the merge trip's, BASELINE=0 the unbroken run
	@scripts/require-tools "$(GOAL)" guix git
	TECHO_E2E_MERGE_TRIP=$(MERGE_TRIP) scripts/server-env python3 -B $(PLANS)/check-e2e-breakages.py $(if $(filter 0,$(BASELINE)),--no-baseline)

# What gates a merge (.plans/README.md, "What gates a merge"): the specs,
# the lint, and the quick run of the production mutation suites: each
# mutant meets first the tests its record names as failing for it, and
# the whole suite only when none of them fails, as a new mutant's does
# (mutation_runner.py, --quick).  Each quick run rewrites its suite's
# record as a quick record.  SUITES names them as check-NAME-mutations.py
# does, e.g. `make check-slice SUITES="shell"`.  On the host a slice adds
# `make check-e2e TRANSPORT=url` and `make check-e2e-kills KILL_TRIPS=both
# TRANSPORT=url`; a milestone's exit runs both without the variables, and
# `make check-e2e-breakages MERGE_TRIP=0`; the canary runs the breakages whole.
SUITES ?= shell store queue tree scan
check-slice: check-help check-version test checkdoc ## The gate: the specs, the lint, the quick mutation run of SUITES (default: shell store queue tree scan), which rewrites their records as quick records, and the records check
	@scripts/require-tools "$(GOAL)" $(EMACS) $(PYTHON)
	TECHO_JOBS=$${TECHO_JOBS:-6} $(PYTHON) -B $(PLANS)/run_together.py --jobs 1 \
	  $(foreach s,$(SUITES),'check-$(s)-mutations.py --quick $(PLANS)/$(s)-mutations.md --report $(PLANS)/$(s)-mutations.md')
	$(PYTHON) -B $(PLANS)/check-e2e-breakages.py --sites
	$(MAKE) check-frozen-sites
	$(MAKE) check-records

check-frozen-sites: ## Check that each frozen mutant still has its one site in the code, and run none
	@scripts/require-tools "$(GOAL)" $(PYTHON)
	@set -e; for s in $(FROZEN_ALONE) $(FROZEN_TOGETHER); do \
	  $(PYTHON) -B $(PLANS)/check-$$s-mutations.py --sites; done

# No gate: the M0 prototypes, the probes, the explorations and the
# prototypes' and models' mutants, once a milestone on an idle machine.
# The probes measure time and kill processes, so they run before the
# checks that load every core.  A layer that twice finds a defect the
# gates missed goes back into check-slice.
check-canary: check-prototypes check-probes check-models check-frozen-mutations ## No gate: the prototypes' specs, the probes, the explorations and the frozen mutation suites, then the records check with the models' counts
	$(MAKE) check-records MODELS=1
