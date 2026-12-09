#!/bin/sh
# Fixture tests for nav. Builds a throwaway repo in a temp dir and checks each
# query, in ctags mode (when Universal Ctags is installed) and in grep mode.
# Usage: sh test.sh   (exit status is the number of failed checks, capped at 1)
set -u
LC_ALL=C
export LC_ALL
# A user's own call log (Direction 005) never sees fixture calls; log_tests sets
# its own.
unset SP_LOG SP_LOG_LEVEL SP_LOG_META
# Nor a per-machine workspace map (adr-0015 §2): ws_tests sets its own.
SP_WORKSPACES=/nonexistent/sp-workspaces
export SP_WORKSPACES

HERE=$(cd "$(dirname "$0")" && pwd -P)
SP=${SP_UNDER_TEST:-$HERE/sp}
NAV=$HERE/nav
TMP=$(mktemp -d "${TMPDIR:-/tmp}/navtest.XXXXXX")
TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "$TMP"' EXIT INT TERM
R=$TMP/repo
fails=0
pass=0

ok() { pass=$((pass + 1)); echo "PASS  $1"; }
no() { fails=$((fails + 1)); echo "FAIL  $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/      | /'; }
has() { printf '%s\n' "$2" | grep -q -- "$3" && ok "$1" || no "$1" "$2"; }
hasnt() { printf '%s\n' "$2" | grep -q -- "$3" && no "$1" "$2" || ok "$1"; }

mkfile() { mkdir -p "$(dirname "$1")"; cat >"$1"; }

build() {
	rm -rf "$R"
	mkdir -p "$R"
	git -C "$R" init -q
	mkfile "$R/src/auth/session.py" <<'EOF'
class Session:
    def refresh(self):
        return True


def helper_unique_fn():
    return EVENT
EOF
	mkfile "$R/src/consts.py" <<'EOF'
EVENT = "launch_event_name"
EOF
	mkfile "$R/src/util.sh" <<'EOF'
# Indexing follows ADR 0002; the old way was ADR 0001.
build_index() {
	echo index
}

start() {
	:
}

usage() {
	cat <<USAGE
usage: util
USAGE
}
EOF
	mkfile "$R/src/cache.py" <<'EOF'
def refresh():
    return _conn


_conn = None
EOF
	mkfile "$R/tests/test_rig.py" <<'EOF'
def only_in_tests_helper():
    return 1


class Rig:
    def seq_cursor(self):
        return 0
EOF
	mkfile "$R/docs/tasks/005-classes.md" <<'EOF'
Bare `refresh` is ambiguous.
Hinted `refresh` (src/cache.py) is anchored.
Hint miss `_conn` (src/auth/session.py) stays unlinked.
Plain `start` stays unlinked.
Test-only `only_in_tests_helper` stays unlinked.
Qualified but test-only `Rig.seq_cursor` stays unlinked.
A directory is not a module: `src.helper_unique_fn` stays unlinked.
EOF
	mkfile "$R/docs/adr/0001-old.md" <<'EOF'
---
id: docs/adr/0001-old.md
title: "Old"
relates: []
---
Old rule for `Session.refresh`.
EOF
	mkfile "$R/docs/adr/0002-new.md" <<'EOF'
---
id: docs/adr/0002-new.md
title: "New"
supersedes: [docs/adr/0001-old.md]
relates: []
---
New rule for `Session.refresh` and `build_index`.
EOF
	mkfile "$R/docs/directions/001-a.md" <<'EOF'
---
id: docs/directions/001-a.md
title: "A"
intent: Direction A intent.
relates: []
---
Constrains `build_index`.
EOF
	mkfile "$R/docs/directions/002-b.md" <<'EOF'
---
id: docs/directions/002-b.md
title: "B"
intent: Direction B intent.
supersedes:
  - docs/directions/001-a.md
relates: []
---
EOF
	mkfile "$R/docs/epics/001-e.md" <<'EOF'
---
id: docs/epics/001-e.md
title: "E"
intent: Epic E intent.
relates: [docs/directions/002-b.md]
---
EOF
	mkfile "$R/docs/tasks/001-t.md" <<'EOF'
---
id: docs/tasks/001-t.md
title: "T"
intent: Task T intent.
relates: [docs/adr/0002-new.md, docs/epics/001-e.md]
---
Touches `Session.refresh`, `build_index` and `helper_unique_fn()` together.
Once named `removed_symbol_xyz`; emits `launch_event_name`.
EOF
	mkfile "$R/docs/tasks/002-noint.md" <<'EOF'
---
id: docs/tasks/002-noint.md
title: "No intent here"
relates:
  - docs/missing/404.md
---
EOF
	mkfile "$R/docs/plans/001-p.md" <<'EOF'
---
id: docs/plans/001-p.md
relates: [docs/tasks/001-t.md]
---
Step on `Session.refresh`.
EOF
	mkfile "$R/docs/plans/002-q.md" <<'EOF'
---
id: docs/plans/002-q.md
relates: [docs/tasks/001-t.md]
---
Next step on `Session.refresh`.
EOF
	mkfile "$R/docs/plans/LEDGER.md" <<'EOF'
- docs/plans/001-p.md — implemented 2026-10-05 — verification: 3/3 passed
EOF
	mkfile "$R/docs/probes/probe-a.md" <<'EOF'
---
id: probe-a
status: reconciled
---
Found `Session.refresh` slow.
EOF
	mkfile "$R/docs/probes/probe-b.md" <<'EOF'
---
id: probe-b
status: open
---
Still on `Session.refresh`.
EOF
	mkfile "$R/docs/knowledge/notes.md" <<'EOF'
Research on `Session.refresh`.
EOF
	mkfile "$R/docs/handbook/index.md" <<'EOF'
# Handbook
EOF
	mkfile "$R/docs/handbook/gotchas.md" <<'EOF'
# Gotchas

### Refresh races
Moment: two tabs call `Session.refresh` (src/auth/session.py) at once.
Reflex: retry. Instead: serialise. Again: `Session.refresh` (src/auth/session.py).
Because: not recorded. Stage: provisional. Source: `Session.refresh` (src/auth/session.py) · probe-b.

### Unrelated
Moment: `build_index` (src/util.sh) is slow.
Because: not recorded. Stage: provisional.
EOF
	mkfile "$R/docs/PRODUCT.md" <<'EOF'
# Product

| ID | Decision | Rationale | Supersedes | Date |
|----|----------|-----------|------------|------|
| <a id="D-001"></a>D-001 | One user. | Simple. | — | 2026-01-01 |
| <a id="D-002"></a>D-002 | One user, many devices. | Reach. | D-001 | 2026-02-01 |

- X-001 — No billing — never.
EOF
	mkfile "$R/docs/product/stories/001-s.md" <<'EOF'
---
id: docs/product/stories/001-s.md
relates:
  - docs/PRODUCT.md#D-002
---
Bounded by docs/PRODUCT.md#D-002 and docs/PRODUCT.md#X-001.
EOF
	mkfile "$R/docs/product/probes/probe-p.md" <<'EOF'
---
id: probe-p
status: resolved
---
Superseded docs/PRODUCT.md#D-001 with D-002.
EOF
	mkfile "$R/docs/research/lab.md" <<'EOF'
The lab's own D-002 and D-0021 are not product decisions.
EOF
	# Field shapes (probe-2026-10-09-nav-in-field-use F5, F6, F9).
	mkfile "$R/tools/extra.py" <<'EOF'
def prose_sup_fn():
    return 1
EOF
	mkfile "$R/docs/adr/0010-before.md" <<'EOF'
---
id: docs/adr/0010-before.md
title: Before
---
Uses `prose_sup_fn`.
EOF
	mkfile "$R/docs/adr/0011-after.md" <<'EOF'
---
id: docs/adr/0011-after.md
title: After
supersedes:
  - docs/adr/0010-before.md (rules 4-6: the adoption-time mode)
---
Uses `prose_sup_fn`.
EOF
	mkfile "$R/docs/handbook/commands.md" <<'EOF'
# Commands

## Run the extra tool

- Run `prose_sup_fn` (tools/extra.py) once.
- Stage: provisional
EOF
	mkfile "$R/docs/directions/007-d.md" <<'EOF'
---
id: "007"
title: "D7"
intent: "D seven"
---
EOF
	mkfile "$R/docs/tasks/007-t.md" <<'EOF'
---
id: "007"
title: "T7"
relates: ["epic-007", "adr-0010"]
intent: "T seven"
---
EOF
	mkfile "$R/docs/epics/007-e.md" <<'EOF'
---
id: "epic-007"
title: "E7"
relates: ["007"]
intent: "E seven"
---
EOF
	mkfile "$R/docs/plans/007-p.md" <<'EOF'
---
id: "007"
title: "P7"
relates: ["adr-0010", "007"]
---
EOF
	# Kind-prefixed ids and both supersession edges (Task 022; ADRs 0005, 0006).
	mkfile "$R/tools/kp.py" <<'EOF'
def kp_fn():
    return 1


def own_fn():
    return 2


def legacy_fn():
    return 3
EOF
	mkfile "$R/docs/adr/0020-k.md" <<'EOF'
---
id: adr-0020
title: "K"
relates: []
---
Uses `kp_fn`.
EOF
	mkfile "$R/docs/adr/0021-k2.md" <<'EOF'
---
id: adr-0021
title: "K2"
supersedes: [adr-0020]
relates: []
---
Uses `kp_fn`.
EOF
	mkfile "$R/docs/adr/0022-own.md" <<'EOF'
---
id: adr-0022
title: "Own"
superseded-by:
  - adr-0023
---
Uses `own_fn`.
EOF
	mkfile "$R/docs/adr/0023-own2.md" <<'EOF'
---
id: adr-0023
title: "Own2"
---
Uses `own_fn`.
EOF
	mkfile "$R/docs/adr/0024-legacy.md" <<'EOF'
---
id: adr-0024
title: "Legacy"
status: superseded by adr-0025
---
Uses `legacy_fn`.
EOF
	mkfile "$R/docs/adr/0025-legacy2.md" <<'EOF'
---
id: adr-0025
title: "Legacy2"
---
Uses `legacy_fn`.
EOF
	mkfile "$R/docs/directions/030-d.md" <<'EOF'
---
id: direction-030
title: "D30"
created: 2026-10-09
intent: D thirty.
supersedes: [docs/directions/002-b.md]
relates:
  - probe-b
  - docs/directions/002-b.md
---
EOF
	mkfile "$R/docs/directions/031-d.md" <<'EOF'
---
id: direction-031
title: "D31"
intent: D thirty-one.
relates: ["007"]
---
EOF
	mkfile "$R/docs/epics/030-e.md" <<'EOF'
---
id: epic-030
title: "E30"
created: 2026-10-09
intent: E thirty.
relates: [direction-030]
---
EOF
	mkfile "$R/docs/tasks/030-t.md" <<'EOF'
---
id: task-030
title: "T30"
intent: T thirty.
relates: [adr-0021, probe-b, epic-030]
---
EOF
	mkfile "$R/docs/tasks/031-x.md" <<'EOF'
---
id: docs/tasks/031-x.md
title: "T31"
intent: T thirty-one.
relates: [epic-030]
---
EOF
	mkfile "$R/docs/plans/030-p.md" <<'EOF'
---
id: plan-030
title: "P30"
relates: [task-031]
---
EOF
	mkfile "$R/docs/tasks/032-a.md" <<'EOF'
---
title: "T32a"
---
EOF
	mkfile "$R/docs/tasks/032-b.md" <<'EOF'
---
title: "T32b"
---
EOF
	# Well-formedness (Task 023): one clean doc, and one of each problem.
	mkfile "$R/docs/tasks/040-clean.md" <<'EOF'
---
id: task-040
title: "Clean"
created: 2026-10-09
intent: Clean task.
relates: [epic-030]
---
EOF
	mkfile "$R/docs/adr/0030-map.md" <<'EOF'
---
id: adr-0030
title: "Map"
created: 2026-10-09
supersedes:
  - adr-0020: absorbed the first half
---
EOF
	mkfile "$R/docs/tasks/041-bad.md" <<'EOF'
---
id: task-041
title: "unclosed
created: 2026-10-09
---
EOF
	mkfile "$R/docs/tasks/042-open.md" <<'EOF'
---
id: task-042
title: "Open"
EOF
	mkfile "$R/docs/tasks/043-status.md" <<'EOF'
---
id: task-043
title: "Status"
created: 2026-10-09
intent: Has a status.
status: done
relates: [epic-030]
---
EOF
	mkfile "$R/docs/epics/031-down.md" <<'EOF'
---
id: epic-031
title: "Down"
created: 2026-10-09
intent: Points down.
relates: [task-040, direction-030]
---
EOF
	mkfile "$R/docs/tasks/044-cross.md" <<'EOF'
---
id: task-044
title: "Cross"
created: 2026-10-09
intent: Links out.
relates: [other/docs/tasks/001-x.md, "orchestrator:probe-x"]
---
EOF
	cat >>"$R/docs/handbook/gotchas.md" <<'EOF'

### No stage here
Moment: something. Because: not recorded.
EOF
	# Doc reads (Task 025): headings, item ids, a fenced line that is no heading.
	mkfile "$R/docs/probes/probe-c.md" <<'EOF'
---
id: probe-c
title: "Probe C"
status: open
relates: [task-030]
---

# Probe: C

## Trigger

Something.

## Findings

- F3. Third finding.
  continues here.
- F30. Thirtieth finding.

**D1 — A decision.** Text.

```sh
# not a heading
```

### Q2 Open question

Body of Q2.

## Deliberation

Last.
EOF
	# Output contract (Direction 004 Constraint 9): a file with more definitions
	# than an answer shows, and one signature longer than a line may be.
	{
		i=1
		while [ $i -le 80 ]; do printf 'def many_fn_%02d():\n    return %d\n\n\n' $i $i; i=$((i + 1)); done
		printf 'def long_sig(%s):\n    return 0\n' "$(i=1; while [ $i -le 12 ]; do printf 'a_rather_long_parameter_name_%02d, ' $i; i=$((i + 1)); done)z"
	} >"$R/tools/big.py"
	git -C "$R" add -A
	git -C "$R" -c user.name=t -c user.email=t@t commit -q -m fixture
}

# contract <name> <answer>: the header first, no line over 200 bytes, and at
# most 60 lines unless a "+N more" line says what was cut.
contract() {
	bad=$(printf '%s\n' "$2" | awk -v n="$1" '
		NR == 1 && $0 !~ /^sp / { print "line 1 is not the sp header: " $0 }
		length($0) > 200 { print "line " NR " is " length($0) " bytes" }
		/\+[0-9]+ more/ { more = 1 }
		END { if (NR > 60 && !more) print NR " lines with no +N more line" }')
	[ -z "$bad" ] && ok "$1" || no "$1" "$bad"
}

# 36. migrate (Task 027, adr-0007), on its own fixture: every case it settles by
# rule, the ones it leaves to the settle file, and what it never touches.
M=$TMP/mig
build_mig() {
	rm -rf "$M"
	mkdir -p "$M"
	git -C "$M" init -q
	mkfile "$M/docs/directions/001-a.md" <<'EOF'
---
id: docs/directions/001-a.md
title: "A"
created: 2026-01-01
relates: []
---

# Direction 001: A
EOF
	mkfile "$M/docs/directions/002-b.md" <<'EOF'
---
id: "002"
title: "B"
created: 2026-01-02
relates: ["001"]
---

# Direction 002: B
EOF
	mkfile "$M/docs/epics/001-e.md" <<'EOF'
---
id: "001"
title: "E"
created: 2026-01-03
relates: ["002"]
---

# Epic 001: E
EOF
	mkfile "$M/docs/tasks/001-t.md" <<'EOF'
---
id: "001"
title: "T1"
created: 2026-01-04
relates: ["001"]
---

# Task 001: T1
EOF
	mkfile "$M/docs/tasks/002-t.md" <<'EOF'
---
id: "002"
title: "T2"
created: 2026-01-04
relates:
  - "003"
  - docs/tasks/001-t.md
---

# Task 002: T2
EOF
	mkfile "$M/docs/tasks/003-t.md" <<'EOF'
---
id: "003"
title: "T3"
created: 2026-01-04
relates: []
---
EOF
	mkfile "$M/docs/plans/003-p.md" <<'EOF'
---
id: "003"
title: "P3"
created: 2026-01-05
relates: ["003"]
---
EOF
	mkfile "$M/docs/plans/001-p.md" <<'EOF'
---
id: "001"
title: "P1"
created: 2026-01-05
relates: ["001"]
---
EOF
	mkfile "$M/docs/adr/0001-a.md" <<'EOF'
---
id: "0001"
title: "ADR A"
created: 2026-01-06
relates: ["001"]
---

# ADR 0001

This follows Direction 001.
EOF
	mkfile "$M/docs/adr/0002-b.md" <<'EOF'
---
id: adr-0002
title: "ADR B"
created: 2026-01-07
relates: ["002"]
supersedes:
  - docs/adr/0001-a.md (whole, and the rest
    of what it said)
---

# ADR 0002

Nothing cited here.
EOF
	mkfile "$M/docs/adr/0003-c.md" <<'EOF'
---
id: adr-0003
title: "ADR C"
created: 2026-01-08
relates: []
supersedes:
  - docs/adr/0002-b.md: rules 1-2
---

# ADR 0003
EOF
	mkfile "$M/docs/adr/0004-d.md" <<'EOF'
---
id: docs/adr/0004-d.md
title: "ADR D"
status: "superseded by docs/adr/0005-e.md"
created: 2026-01-09
relates: []
---

# ADR 0004
EOF
	mkfile "$M/docs/adr/0005-e.md" <<'EOF'
---
id: adr-0005
title: "ADR E"
created: 2026-01-10
relates: []
---

# ADR 0005
EOF
	mkfile "$M/docs/adr/0006-f.md" <<'EOF'
---
id: adr-0006
title: "ADR F"
status: superseded
created: 2026-01-11
relates: []
---

# ADR 0006
EOF
	mkfile "$M/docs/plans/deep.md" <<'EOF'
# Deepening "candidates"

Body.
EOF
	mkfile "$M/docs/tasks/004-nofm.md" <<'EOF'
# Task 004: Four

Body.
EOF
	mkfile "$M/docs/tasks/005-x.md" <<'EOF'
---
id: task-005
title: "T5"
created: 2026-01-12
relates: ["orchestrator:probe-x"]
---
EOF
	mkfile "$M/docs/tasks/006-y.md" <<'EOF'
---
id: task-006
title: "T6"
created: 2026-01-12
relates: [docs/adr/0005-old-slug.md]
---
EOF
	mkfile "$M/docs/probes/probe-2026-01-01-p.md" <<'EOF'
---
id: docs/probes/probe-2026-01-01-p.md
title: "P"
created: 2026-01-01
status: open
relates: ["002"]
---

Works from Task 002.
EOF
	mkfile "$M/CONTEXT.md" <<'EOF'
# Context
EOF
	git -C "$M" add -A
	git -C "$M" -c user.name=t -c user.email=t@t commit -q -m fixture
}

msum() { (cd "$M" && find . -name .git -prune -o -type f -print | sort | xargs cksum); }

migrate_tests() {
	build_mig
	before=$(msum)
	# The first call on a new repo regenerates the state: migrate must work then.
	out=$(cd "$M" && nav migrate)
	has "$mode 36Q migrate on a cold state" "$(printf '%s\n' "$out" | sed -n 2p)" '^migrate   preview: '
	hasnt "$mode 36R ... with no error" "$out" "can't open\|No such file"
	# Resolver: the not-downward rule (rs), seen through check.
	out=$(cd "$M" && nav check docs/directions/002-b.md)
	hasnt "$mode 36a a Direction's bare id: not-downward settles it" "$out" 'is ambiguous'
	out=$(cd "$M" && nav check docs/tasks/002-t.md)
	hasnt "$mode 36b a Task's sibling id: not-downward settles it" "$out" 'is ambiguous'
	out=$(cd "$M" && nav check docs/adr/0001-a.md)
	has "$mode 36c an ADR's bare id stays ambiguous" "$out" '001 is ambiguous'

	# Preview: counts, the settle file, the diff; nothing written.
	out=$(cd "$M" && nav migrate)
	sf=$M/.git/nav/migrate.settle
	has "$mode 36d preview: summary first" "$(printf '%s\n' "$out" | sed -n 2p)" '^migrate   preview: [0-9]* docs change'
	has "$mode 36e before counts" "$out" '^before    [0-9]* artifacts · [0-9]* breaking'
	has "$mode 36f after counts" "$out" '^after     [0-9]* artifacts · [0-9]* breaking'
	has "$mode 36g the settle file and its open lines" "$out" "^settle    7 open: $sf"
	has "$mode 36S next comes in the head" "$(printf '%s\n' "$out" | head -n 8)" '^next      review the diff and answer each settle line'
	has "$mode 36T left: a count and a file, not a list" "$out" "^left      1 links and ids left as they are: $M/.git/nav/migrate.left"
	has "$mode 36U the cap names --all" "$out" '^more      +[0-9]* more lines (sp migrate --all prints them all'
	has "$mode 36V a renamed path: its number is a guess" "$(cat "$M/.git/nav/migrate.settle")" '^docs/tasks/006-y.md	relates	docs/adr/0005-old-slug.md	adr-0005	# guess · resolves to no doc'
	has "$mode 36h the diff follows" "$out" '^-id: "0001"$'
	contract "$mode 36i contract: migrate" "$out"
	[ "$before" = "$(msum)" ] && ok "$mode 36j preview writes nothing in the work tree" || no "$mode 36j preview writes nothing in the work tree"
	s=$(cat "$sf" 2>/dev/null)
	has "$mode 36k settle: a body citation is a guess" "$s" '^docs/adr/0001-a.md	relates	001	direction-001	# guess · candidates: direction-001 epic-001 task-001 plan-001$'
	has "$mode 36l settle: no citation is blank" "$s" '^docs/adr/0002-b.md	relates	002		# candidates: direction-002 task-002$'
	has "$mode 36m settle: a bare superseded status" "$s" '^docs/adr/0006-f.md	superseded-by	status: superseded		# name its successor$'
	has "$mode 36n settle: a probe's citation" "$s" '^docs/probes/probe-2026-01-01-p.md	relates	002	task-002	# guess'
	has "$mode 36X settle: an Epic and a Direction above a Task are not ranked" "$s" '^docs/tasks/001-t.md	relates	001		# candidates: direction-001 epic-001$'
	has "$mode 36Y settle: no self and nothing below, nor a guess from its own heading" "$s" '^docs/plans/001-p.md	relates	001		# candidates: direction-001 epic-001 task-001$'
	out=$(cd "$M" && nav migrate --all)
	hasnt "$mode 36o --all: no cap" "$out" '^more      +'
	[ -s "$M/.git/nav/migrate.diff" ] && ok "$mode 36p the whole diff is kept" || no "$mode 36p the whole diff is kept"

	# A settle file that is not ready refuses, and writes nothing.
	cp "$sf" "$TMP/settle"
	out=$(cd "$M" && nav migrate --apply --settle "$TMP/settle")
	has "$mode 36q a blank answer refuses" "$out" 'line 2 has no answer'
	sed 's#^\(docs/adr/0002-b.md	relates	002	\)#\1adr-0005#' "$sf" >"$TMP/settle"
	out=$(cd "$M" && nav migrate --apply --settle "$TMP/settle")
	has "$mode 36r an answer that is no candidate refuses" "$out" 'line 2: adr-0005 is not a candidate'
	[ "$before" = "$(msum)" ] && ok "$mode 36s a refused apply writes nothing" || no "$mode 36s a refused apply writes nothing"

	# Apply with a reviewed settle file.
	awk -F'\t' 'BEGIN { OFS = "\t" } $1 == "docs/adr/0002-b.md" { $4 = "direction-002" } $1 == "docs/adr/0006-f.md" { $4 = "adr-0005" } $1 == "docs/tasks/001-t.md" { $4 = "epic-001" } $1 == "docs/plans/001-p.md" { $4 = "task-001" } { print }' "$sf" >"$TMP/settle"
	out=$(cd "$M" && nav migrate --apply --settle "$TMP/settle")
	has "$mode 36t apply: the after counts are live" "$out" '^after     [0-9]* artifacts · 0 breaking'
	out=$(cd "$M" && nav check --all)
	has "$mode 36u check: 0 breaking after apply" "$out" '^check     [0-9]* artifacts · 0 breaking'
	out=$(cd "$M" && nav tree adr-0006)
	has "$mode 36W tree: both edges name one successor once" "$(printf '%s\n' "$out" | sed -n 2p)" 'superseded by adr-0005\]$'
	has "$mode 36v ids are kind-prefixed" "$(cat "$M/docs/tasks/002-t.md")" '^id: task-002$'
	has "$mode 36w a block list keeps its form" "$(cat "$M/docs/tasks/002-t.md")" '^  - task-003$'
	has "$mode 36x an inline list keeps its form" "$(cat "$M/docs/epics/001-e.md")" '^relates: \[direction-002\]$'
	has "$mode 36y a settled link" "$(cat "$M/docs/adr/0001-a.md")" '^relates: \[direction-001\]$'
	has "$mode 36Z a settled upward link" "$(cat "$M/docs/tasks/001-t.md")" '^relates: \[epic-001\]$'
	has "$mode 36Z2 a sole Task above a Plan settles by rule" "$(cat "$M/docs/plans/003-p.md")" '^relates: \[task-003\]$'
	has "$mode 36z a note leaves supersedes" "$(sed -n '/^supersedes:/,/^[a-z]/p' "$M/docs/adr/0002-b.md")" '^  - adr-0001$'
	hasnt "$mode 36A its continuation goes too" "$(awk 'NR > 1 && /^---$/ { exit } { print }' "$M/docs/adr/0002-b.md")" 'of what it said'
	has "$mode 36B the note lands in the body" "$(tail -n 1 "$M/docs/adr/0002-b.md")" '^Supersession note: adr-0001 (whole, and the rest of what it said)$'
	has "$mode 36C a mapping's note lands too" "$(tail -n 1 "$M/docs/adr/0003-c.md")" '^Supersession note: adr-0002 (rules 1-2)$'
	has "$mode 36D the predecessor gets superseded-by" "$(cat "$M/docs/adr/0001-a.md")" '^  - adr-0002$'
	has "$mode 36E a legacy status gets both edges" "$(cat "$M/docs/adr/0005-e.md")" '^  - adr-0004$'
	has "$mode 36F ... and its status stays" "$(cat "$M/docs/adr/0004-d.md")" '^status: "superseded by docs/adr/0005-e.md"$'
	has "$mode 36G a settled successor" "$(cat "$M/docs/adr/0006-f.md")" '^  - adr-0005$'
	has "$mode 36H frontmatter for a numbered doc" "$(sed -n 1,6p "$M/docs/tasks/004-nofm.md")" '^id: task-004$'
	has "$mode 36I ... its title from the heading" "$(sed -n 1,6p "$M/docs/tasks/004-nofm.md")" '^title: "Task 004: Four"$'
	has "$mode 36J an unnumbered doc takes the next free number" "$(sed -n 1,6p "$M/docs/plans/deep.md")" '^id: plan-004$'
	has "$mode 36K ... and its quoted title" "$(sed -n 1,6p "$M/docs/plans/deep.md")" '^title: "Deepening \\"candidates\\""$'
	has "$mode 36L another workspace is left" "$(cat "$M/docs/tasks/005-x.md")" 'orchestrator:probe-x'
	git -C "$M" diff --quiet -- CONTEXT.md && ok "$mode 36M CONTEXT.md untouched" || no "$mode 36M CONTEXT.md untouched"
	d=$(git -C "$M" diff -U0 -- docs/adr/0001-a.md | grep '^[-+][^-+]')
	has "$mode 36N the predecessor: only id, links and superseded-by" "$(printf '%s\n' "$d" | grep -v -e '^[-+]id:' -e '^[-+]relates:' -e '^+superseded-by:' -e '^+  - adr-0002$' || echo clean)" '^clean$'
	out=$(cd "$M" && nav migrate)
	has "$mode 36O a second run changes nothing" "$(printf '%s\n' "$out" | sed -n 2p)" '^migrate   preview: 0 docs change'
	out=$(cd "$M" && "$NAV" migrate 2>&1)
	has "$mode 36P nav refuses migrate" "$out" 'run sp migrate'
}

# 37. Help: the command list, and a page per command (D16). Needs no workspace.
help_tests() {
	H=$TMP/nohelp
	mkdir -p "$H"
	for a in "" help --help; do
		# shellcheck disable=SC2086
		out=$(cd "$H" && "$SP" $a 2>/dev/null); st=$?
		has "$mode 37a sp ${a:-(bare)}: the command list" "$out" '^  check '
		has "$mode 37b sp ${a:-(bare)}: points to a command's help" "$out" 'run sp <command> help'
		[ "$st" = 0 ] && ok "$mode 37c sp ${a:-(bare)}: exit 0" || no "$mode 37c sp ${a:-(bare)}: exit 0" "exit $st"
		contract "$mode 37d contract: sp ${a:-(bare)}" "$out"
	done
	for c in def docs module file unresolved search trace check tree frontier outline show log export new supersede relate ledger migrate; do
		for h in help --help; do
			out=$(cd "$H" && "$SP" "$c" "$h" 2>&1); st=$?
			has "$mode 37e $c $h: its own page" "$(printf '%s\n' "$out" | sed -n 1p)" "^sp $c — "
			has "$mode 37f $c $h: usage" "$out" "^usage     sp $c"
			has "$mode 37g $c $h: an example" "$out" "^example   sp $c"
			has "$mode 37h $c $h: the next step" "$out" '^then      '
			[ "$st" = 0 ] && ok "$mode 37i $c $h: exit 0" || no "$mode 37i $c $h: exit 0" "exit $st"
			contract "$mode 37j contract: $c $h" "$out"
		done
	done
	out=$(cd "$H" && "$SP" help check 2>&1)
	has "$mode 37k sp help <command> is its page" "$(printf '%s\n' "$out" | sed -n 1p)" '^sp check — '
	out=$(cd "$H" && "$SP" migrate help 2>&1)
	has "$mode 37l migrate help: the settle file" "$out" 'settle'
	has "$mode 37m migrate help: --apply on the user's word" "$out" "only on the user's word"
	out=$(cd "$R" && "$SP" check help 2>&1)
	hasnt "$mode 37n check help runs no check" "$out" '^check     '
	out=$(cd "$H" && "$SP" frob 2>&1); st=$?
	has "$mode 37o an unknown command says run sp help" "$out" "no command 'frob': run sp help"
	[ "$st" = 2 ] && ok "$mode 37p ... and exits 2" || no "$mode 37p ... and exits 2" "exit $st"
	out=$(cd "$H" && "$SP" help frob 2>&1)
	has "$mode 37q help on an unknown command" "$out" "no command 'frob': run sp help"
	out=$(cd "$R" && "$NAV" trace help 2>&1)
	has "$mode 37r nav: help for a read verb" "$(printf '%s\n' "$out" | sed -n 1p)" '^sp trace — '
	# help is reserved in any slot: as a title it asks for the page, never
	# names a new doc.
	before=$(ls "$R/docs/probes" | wc -l)
	out=$(cd "$R" && nav new probe help 2>&1)
	has "$mode 37s help as a title prints the page" "$(printf '%s\n' "$out" | sed -n 1p)" '^sp new — '
	has "$mode 37t help as a title writes nothing" "$(ls "$R/docs/probes" | wc -l)" "^$before\$"
}

# 38. The call log (Direction 005, task-029, task-030). Run once: the wrapper
# and sp log do not depend on the tool mode.
log_tests() {
	mode=log
	echo "== mode: log"
	build
	H=$TMP/nohelp
	mkdir -p "$H" "$TMP/home"
	LOG=$TMP/state/sp/sp.log
	(cd "$R" && "$SP" tree task-001 >/dev/null 2>&1) # the index, so no call regenerates it
	# Each class of call: a read verb, a usage error, help, no command, outside a
	# workspace, a bad role, and nav. Logged and unlogged answers are identical.
	n=0
	for c in "$R|tree task-001" "$R|show adr-9 Decision" "$R|bogus" "$R|help" "$R|" "$H|tree x" "$R|--role nope tree task-001" "$R/src|file auth/session.py"; do
		d=${c%%|*} a=${c#*|}
		# shellcheck disable=SC2086
		(cd "$d" && HOME=$TMP/home "$SP" $a >"$TMP/u.out" 2>"$TMP/u.err"; echo $? >"$TMP/u.st")
		# shellcheck disable=SC2086
		(cd "$d" && SP_LOG=$LOG "$SP" $a >"$TMP/l.out" 2>"$TMP/l.err"; echo $? >"$TMP/l.st")
		n=$((n + 1))
		cmp -s "$TMP/u.out" "$TMP/l.out" && cmp -s "$TMP/u.err" "$TMP/l.err" && cmp -s "$TMP/u.st" "$TMP/l.st" &&
			ok "log 38a logged = unlogged: sp $a" || no "log 38a logged = unlogged: sp $a" "$(diff "$TMP/u.out" "$TMP/l.out"; diff "$TMP/u.err" "$TMP/l.err"; cat "$TMP/u.st" "$TMP/l.st")"
	done
	out=$(find "$TMP/home" -type f)
	[ -z "$out" ] && ok "log 38b unset writes nothing" || no "log 38b unset writes nothing" "$out"
	(cd "$R" && SP_LOG=$LOG "$NAV" def Session.refresh >/dev/null 2>&1)
	(cd "$R" && SP_LOG=$LOG "$SP" new task "Logged" >/dev/null 2>&1)
	n=$((n + 2))
	[ "$(wc -l <"$LOG" | tr -d ' ')" = "$n" ] && ok "log 38c one record per call, every class" || no "log 38c one record per call, every class" "$(cat "$LOG")"
	has "log 38d a write verb is logged" "$(tail -1 "$LOG")" '"argv":\["new","task","Logged"\]'
	has "log 38e nav is logged as nav" "$(cat "$LOG")" '"name":"nav","argv":\["def","Session.refresh"\]'
	has "log 38f the workspace a subdirectory call resolved" "$(cat "$LOG")" "\"ws\":\"$R\",\"cwd\":\"$R/src\""
	has "log 38g a usage error, with its exit and stderr" "$(cat "$LOG")" "\"exit\":2,.*\"argv\":\\[\"bogus\"\\].*\"stderr\":\"sp: no command 'bogus': run sp help\""
	has "log 38h outside a workspace: exit 3" "$(cat "$LOG")" "\"exit\":3,\"ws\":\"$H\""
	hasnt "log 38i help is never marked" "$(grep '"argv":\["help"\]' "$LOG")" '"marks":\["'
	# Arguments survive tabs, quotes, backslashes and newlines, and rerun exactly.
	arg=$(printf 'a\tb "q" \\ c\nd')
	(cd "$R" && SP_LOG=$LOG CLAUDE_CODE_SESSION_ID=sess-1 "$SP" show task-999 "$arg" >/dev/null 2>&1)
	has "log 38j argv is escaped" "$(tail -1 "$LOG")" '"argv":\["show","task-999","a\\tb \\"q\\" \\\\ c\\nd"\]'
	has "log 38k the session id" "$(tail -1 "$LOG")" '"session":"sess-1"'
	out=$(cd "$H" && SP_LOG=$LOG "$SP" log 2>&1); st=$?
	[ "$st" = 0 ] && ok "log 38l sp log runs outside a workspace" || no "log 38l sp log runs outside a workspace" "exit $st: $out"
	contract "log 38m contract: sp log" "$out"
	has "log 38n failures come first" "$(printf '%s\n' "$out" | sed -n 3p)" '^fail      '
	rerun=$(printf '%s\n' "$out" | grep '^rerun .*bogus' | sed 's/^rerun     //')
	got=$(SP_LOG= sh -c "$rerun" 2>&1)
	has "log 38o a rerun line reproduces the call" "$got" "no command 'bogus'"
	rerun=$(printf '%s\n' "$out" | grep '^rerun .*show task-999 "' | sed 's/^rerun     //')
	has "log 38p a multi-line argument reruns on one line" "$rerun" "\"\$(printf 'a\\\\tb"
	(cd "$R" && SP_LOG=$LOG "$SP" bogus >/dev/null 2>&1)
	has "log 38q identical calls fold" "$(cd "$H" && SP_LOG=$LOG "$SP" log 2>&1)" '^fail      ×2 · last '
	# A log that cannot be written costs one stderr line, never the answer.
	: >"$TMP/afile"
	for bad in "$TMP/afile/sp.log" "rel.log"; do
		out=$(cd "$R" && SP_LOG=$bad "$SP" tree task-001 2>"$TMP/l.err"); st=$?
		[ "$st" = 0 ] && ok "log 38r unwritable $bad: exit kept" || no "log 38r unwritable $bad: exit kept" "exit $st"
		[ "$out" = "$(cd "$R" && "$SP" tree task-001 2>/dev/null)" ] && ok "log 38s unwritable $bad: answer kept" || no "log 38s unwritable $bad: answer kept" "$out"
		[ "$(grep -c 'SP_LOG not written' "$TMP/l.err")" = 1 ] && [ "$(wc -l <"$TMP/l.err" | tr -d ' ')" = 1 ] &&
			ok "log 38t unwritable $bad: one stderr line" || no "log 38t unwritable $bad: one stderr line" "$(cat "$TMP/l.err")"
	done
	[ ! -e "$R/rel.log" ] && ok "log 38u a relative path is never written" || no "log 38u a relative path is never written"
	(cd "$R" && SP_LOG=$LOG "$SP" outline task-001 >/dev/null 2>&1)
	hasnt "log 38v the default stores no answer" "$(tail -1 "$LOG")" '"stdout":'
	(cd "$R" && SP_LOG=$LOG SP_LOG_LEVEL=full "$SP" outline task-001 >/dev/null 2>&1)
	has "log 38w SP_LOG_LEVEL=full stores it" "$(tail -1 "$LOG")" '"stdout":"sp outline task-001 '
	# migrate runs sp check on a copy; the record keeps the workspace of the call.
	(cd "$R" && SP_LOG=$LOG "$SP" migrate >/dev/null 2>&1)
	has "log 38w2 a nested sp leaves the workspace alone" "$(tail -1 "$LOG")" "\"ws\":\"$R\",\"cwd\":\"$R\",\"name\":\"sp\",\"argv\":\\[\"migrate\"\\]"
	# A cut answer is flagged: sp log over many distinct failures stops at 60 lines.
	i=0
	while [ $i -lt 25 ]; do (cd "$R" && SP_LOG=$LOG "$SP" "nope$i" >/dev/null 2>&1); i=$((i + 1)); done
	out=$(cd "$H" && SP_LOG=$LOG "$SP" log 2>&1)
	has "log 38x a long sp log is cut" "$out" '^more      +'
	has "log 38y ... and its record says so" "$(tail -1 "$LOG")" '"argv":\["log"\],.*"cut":true'
	out=$(cd "$H" && "$SP" log 2>&1); st=$?
	has "log 38z unset: sp log says so" "$out" 'SP_LOG is unset'
	[ "$st" = 2 ] && ok "log 38z2 ... and exits 2" || no "log 38z2 ... and exits 2" "exit $st"
}

# 39. frontier (task-031): one artifact per what-next class, each non-class
# neighbour beside it, on its own fixture, so the rows are exact.
FR=$TMP/front
fm() { # fm <path> <id> <relates> [extra frontmatter line]
	mkfile "$FR/$1" <<EOF
---
id: $2
title: "$2 title"
created: 2026-10-13
relates: [$3]
${4:-}
---

# $2
EOF
}
build_front() {
	rm -rf "$FR"
	mkdir -p "$FR"
	git -C "$FR" init -q
	fm docs/product/directions/001-pd.md product-direction-001 ""
	fm docs/product/directions/002-pd.md product-direction-002 ""
	fm docs/product/stories/001-s.md story-001 "product-direction-002"
	fm docs/product/stories/002-s.md story-002 "product-direction-002"
	fm docs/product/probes/probe-p.md probe-p "story-002" "status: open"
	fm docs/directions/001-d.md direction-001 "" "intent: Direction one is for the fixture."
	fm docs/directions/002-d.md direction-002 "story-002"
	fm docs/directions/003-d.md direction-003 ""
	fm docs/directions/004-old.md direction-004 "" "superseded-by: [direction-005]"
	fm docs/directions/005-new.md direction-005 "" "supersedes: [direction-004]"
	fm docs/epics/001-e.md epic-001 "direction-002"
	fm docs/epics/002-e.md epic-002 "direction-002"
	fm docs/tasks/001-t.md task-001 "epic-002" "status: done"
	fm docs/tasks/002-t.md task-002 "epic-002"
	fm docs/tasks/003-t.md task-003 "epic-002"
	fm docs/tasks/004-t.md task-004 "epic-002"
	fm docs/tasks/005-t.md task-005 "direction-003"
	fm docs/tasks/006-t.md task-006 "direction-005"
	fm docs/plans/001-p.md plan-001 "task-002"
	fm docs/plans/002-p.md plan-002 "task-003"
	fm docs/plans/003-p.md plan-003 "task-005" "status: implemented"
	fm docs/probes/probe-a.md probe-a "task-005" "status: open"
	fm docs/probes/probe-b.md probe-b "task-005" "status: reconciled"
	printf '%s\n' "- plan-001 — implemented 2026-10-13 — verification: 1/1 passed" \
		"- docs/plans/002-p.md — implemented 2026-10-13 — verification: 1/1 passed" >"$FR/docs/plans/LEDGER.md"
	printf '%s\n' "- task-003 — done 2026-10-13 — effect: seen" "- task-004 — done 2026-10-13 — effect: seen" \
		"- task-004 — effect not achieved 2026-10-14 — not seen after all" "- task-006 — done 2026-10-13 — effect: seen" >"$FR/docs/tasks/LEDGER.md"
}
frontier_tests() {
	build_front
	out=$(cd "$FR" && nav frontier)
	has "$mode 39a summary first" "$(printf '%s\n' "$out" | sed -n 2p)" '^frontier  workspace · 9 rows · resume 3 · product 1 · story 1 · direction 1 · epic 1 · task 1 · plan 1 · awaiting an observed effect: 1 Task (--awaiting lists them)$'
	has "$mode 39b then line second" "$(printf '%s\n' "$out" | sed -n 3p)" '^then      what-next Phase 3'
	rows=$(printf '%s\n' "$out" | sed 1,3d | awk '{ print $1, $2, $3 }' | tr '\n' '|')
	want='resume probe-a open|resume probe-p open|resume task-004 effect|product product-direction-001 childless|story story-001 unengineered|direction direction-001 childless|epic epic-001 childless|task task-001 unplanned|plan plan-003 unimplemented|'
	[ "$rows" = "$want" ] && ok "$mode 39c exactly the class rows, in stage order" || no "$mode 39c exactly the class rows, in stage order" "$out"
	has "$mode 39d a row carries its skill and intent" "$out" '^direction direction-001  childless → /breakdown · Direction one is for the fixture\.$'
	has "$mode 39e a missing intent says so" "$out" '^epic      epic-001  childless → /breakdown · no intent line$'
	has "$mode 39f a probe row adds its title" "$out" 'probe-a  open probe → bottom-up · no intent line (title: probe-a title)$'
	has "$mode 39g a product probe goes to reflect" "$out" 'probe-p  open probe → reflect'
	hasnt "$mode 39h a written status: is not state" "$out" 'task-003\|task-006'
	hasnt "$mode 39i awaiting is a count, not a row" "$out" 'task-002'
	hasnt "$mode 39j superseded is never on the frontier" "$out" 'direction-004'
	hasnt "$mode 39k a Direction broken into Tasks is not childless" "$out" 'direction-003\|direction-005'
	hasnt "$mode 39l a ledgered Plan, by id or path, is not a row" "$out" 'plan-001\|plan-002'
	contract "$mode 39m contract: frontier" "$out"
	touch -t 202601010000 "$FR/docs/probes/probe-a.md"
	out=$(cd "$FR" && SP_TODAY=2026-01-20 nav frontier)
	has "$mode 39m2 an open probe untouched 14+ days says idle" "$out" 'probe-a  open probe · idle 19 days → bottom-up'
	out=$(cd "$FR" && SP_TODAY=2026-01-10 nav frontier)
	has "$mode 39m3 under 14 days it does not" "$out" 'probe-a  open probe → bottom-up'
	out=$(cd "$FR" && nav frontier --awaiting)
	has "$mode 39n --awaiting lists them last" "$(printf '%s\n' "$out" | tail -1)" '^awaiting  task-002  awaiting an observed effect → observe'
	out=$(cd "$FR" && nav frontier direction-003)
	has "$mode 39o an id reads its subtree" "$(printf '%s\n' "$out" | sed -n 2p)" '^frontier  direction-003 · 2 rows · resume 1 · plan 1 · awaiting an observed effect: 0 Tasks$'
	out=$(cd "$FR" && nav frontier epic-002)
	has "$mode 39p a subtree keeps its awaiting count" "$(printf '%s\n' "$out" | sed -n 2p)" '^frontier  epic-002 · 2 rows · resume 1 · task 1 · awaiting an observed effect: 1 Task (--awaiting lists them)$'
	# A superseded Plan is no Plan: its Task is unplanned again.
	fm docs/plans/004-p.md plan-004 "task-005" "superseded-by: [plan-003]"
	fm docs/tasks/007-t.md task-007 "direction-005"
	fm docs/plans/005-p.md plan-005 "task-007" "superseded-by: [plan-003]"
	out=$(cd "$FR" && nav frontier)
	has "$mode 39q a Task whose only Plan is sealed is unplanned" "$out" '^task      task-007  unplanned'
	hasnt "$mode 39r a sealed Plan is no row" "$out" 'plan-004\|plan-005'
	# A broken link makes the rows above it unsure; an ambiguous one marks its candidates.
	fm docs/tasks/008-t.md task-008 "epic-099"
	out=$(cd "$FR" && nav frontier)
	has "$mode 39s a broken link: one unsure line" "$out" '^unsure    1 relates link names no doc here (first: task-008 -> epic-099): an orphan above may be false; sp check --all$'
	fm docs/tasks/008-t.md task-008 "001"
	out=$(cd "$FR" && nav frontier)
	has "$mode 39t an ambiguous link marks its candidates" "$out" '^epic      epic-001  childless → /breakdown · no intent line · unsure: an ambiguous link may name it (sp check --all)$'
	fm docs/tasks/008-t.md task-008 "repo:direction-001"
	out=$(cd "$FR" && nav frontier)
	hasnt "$mode 39u another workspace is no broken link" "$out" '^unsure'
	# A Direction moved to another workspace is sealed here, by either form, never followed.
	fm docs/directions/006-moved.md direction-006 "" "superseded-by: [other/docs/directions/005-x.md]"
	fm docs/directions/007-moved.md direction-007 "" "superseded-by: [\"other:direction-005\"]"
	out=$(cd "$FR" && nav frontier)
	hasnt "$mode 39u2 superseded into another workspace is never on the frontier" "$out" 'direction-006\|direction-007'
	out=$(cd "$FR" && nav tree direction-006)
	has "$mode 39u3 tree names the successor as written" "$out" 'superseded by other/docs/directions/005-x.md'
	out=$(cd "$FR" && nav frontier task-007 task-008)
	has "$mode 39v frontier takes one id" "$out" 'frontier takes one argument'
	out=$(cd "$FR" && nav tree task-007 --awaiting)
	has "$mode 39w --awaiting is for frontier only" "$out" '\-\-awaiting is for sp frontier'
	E=$TMP/empty
	rm -rf "$E"; mkdir -p "$E"; git -C "$E" init -q
	out=$(cd "$E" && nav frontier)
	has "$mode 39x an empty workspace: 0 rows" "$out" '^frontier  workspace · 0 rows · awaiting an observed effect: 0 Tasks$'
	has "$mode 39y and what to do" "$out" '^then      no Directions here: /shape'
	# adr-0009: a Plan-less build, a deferral and an abandonment are ledger lines.
	out=$(cd "$FR" && nav ledger implemented task-001 "built in abc1234")
	has "$mode 40a a Plan-less implemented line" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-001 — implemented 2026-10-09 — evidence: built in abc1234$'
	out=$(cd "$FR" && nav frontier --awaiting)
	hasnt "$mode 40b it is no longer unplanned" "$out" '^task      task-001'
	has "$mode 40c it awaits an observed effect" "$out" '^awaiting  task-001  awaiting an observed effect'
	has "$mode 40d tree shows it" "$(cd "$FR" && nav tree task-001)" '^tree      task-001 .*\[implemented 2026-10-09\]$'
	out=$(cd "$FR" && nav ledger implemented task-002 "x")
	has "$mode 40e a Task with a live Plan refuses" "$out" 'task-002 has 1 live Plan(s) (plan-001): record each one'
	hasnt "$mode 40f and writes nothing" "$(cat "$FR/docs/tasks/LEDGER.md")" 'task-002 — implemented'
	out=$(cd "$FR" && nav ledger deferred probe-a "x")
	has "$mode 40g deferred takes a direction, epic, task, plan or product artifact" "$out" 'deferred takes a direction, epic, task, plan, product direction, product epic or story, and probe-a is a probe'
	out=$(cd "$FR" && nav ledger deferred direction-003 "parked; reopens after the lab")
	has "$mode 40h a deferred line, in the kind's own ledger" "$(cat "$FR/docs/directions/LEDGER.md")" '^- direction-003 — deferred 2026-10-09 — parked; reopens after the lab$'
	out=$(cd "$FR" && nav frontier)
	hasnt "$mode 40i a deferred subtree is off the rows" "$out" 'plan-003'
	has "$mode 40j and counted on a parked line" "$out" '^parked    deferred 1 · abandoned 0'
	has "$mode 40k summary still first" "$(printf '%s\n' "$out" | sed -n 2p)" '^frontier  workspace'
	out=$(cd "$FR" && nav ledger abandoned epic-001 "will not be built")
	has "$mode 40l an abandoned line" "$(cat "$FR/docs/epics/LEDGER.md")" '^- epic-001 — abandoned 2026-10-09 — will not be built$'
	out=$(cd "$FR" && nav frontier)
	hasnt "$mode 40m an abandoned Epic is no childless row" "$out" '^epic      epic-001'
	has "$mode 40n both counted" "$out" '^parked    deferred 1 · abandoned 1'
	has "$mode 40o tree shows the state" "$(cd "$FR" && nav tree epic-001)" '^tree      epic-001 .*\[abandoned 2026-10-09\]$'
	out=$(cd "$FR" && nav ledger reopened direction-003 "the lab is done")
	out=$(cd "$FR" && nav frontier)
	has "$mode 40p reopened: the later line wins" "$out" '^plan      plan-003  unimplemented'
	has "$mode 40q only the abandoned one is parked" "$out" '^parked    deferred 0 · abandoned 1'
	hasnt "$mode 40r tree shows no reopened state" "$(cd "$FR" && nav tree direction-003 | sed -n 1,2p)" 'reopened'
	# A probe's own abandoned line parks nothing: a Task relating to it stays.
	fm docs/probes/probe-z.md probe-z "" "status: abandoned"
	fm docs/tasks/009-t.md task-009 "probe-z"
	printf -- '- probe-z — abandoned 2026-10-09 — not worth it\n' >>"$FR/docs/probes/LEDGER.md"
	out=$(cd "$FR" && nav frontier)
	has "$mode 40s an abandoned probe parks no Task" "$out" '^task      task-009  unplanned'
	has "$mode 40t and is not counted" "$out" '^parked    deferred 0 · abandoned 1'
	# adr-0009 amendment 2026-10-20: a Direction or Epic finished without children is done.
	fm docs/directions/008-done.md direction-008 ""
	fm docs/epics/005-e.md epic-005 "direction-003"
	out=$(cd "$FR" && nav frontier)
	has "$mode 40u a childless Direction is a row" "$out" '^direction direction-008  childless'
	out=$(cd "$FR" && nav ledger done direction-008 "the host is set up from it")
	has "$mode 40v a done Direction line, in its own ledger" "$(cat "$FR/docs/directions/LEDGER.md")" '^- direction-008 — done 2026-10-09 — effect: the host is set up from it$'
	out=$(cd "$FR" && nav ledger done epic-005 "seen in use")
	has "$mode 40w a done Epic line" "$(cat "$FR/docs/epics/LEDGER.md")" '^- epic-005 — done 2026-10-09 — effect: seen in use$'
	out=$(cd "$FR" && nav frontier)
	hasnt "$mode 40x a done Direction is no row" "$out" '^direction direction-008'
	hasnt "$mode 40y a done Epic is no row" "$out" '^epic      epic-005'
	has "$mode 40z tree shows it" "$(cd "$FR" && nav tree direction-008)" '^tree      direction-008 .*\[done 2026-10-09\]$'
	fm docs/tasks/010-t.md task-010 "direction-008"
	out=$(cd "$FR" && nav frontier)
	has "$mode 40A a done Direction parks nothing below it" "$out" '^task      task-010  unplanned'
	out=$(cd "$FR" && nav ledger done plan-003 "x")
	has "$mode 40B done refuses a plan" "$out" 'done takes a direction, epic, task or story, and plan-003 is a plan'
	# An Epic whose own Tasks manifest names another workspace's Task is broken down
	# there (probe-2026-10-24-frontier-calls-a-cross-repo-epic-childless); never followed.
	fm docs/epics/006-e.md epic-006 "direction-003"
	printf '%s\n' "" "## Tasks" "" "| Task | Repo | Depends on |" "|---|---|---|" \
		"| other:task-007 | other | — |" "| third:task-001 | third | other:task-007 |" "" "## Sequencing" >>"$FR/docs/epics/006-e.md"
	fm docs/epics/007-e.md epic-007 "direction-003"
	printf '%s\n' "" "## Goal" "" "Like other:task-007." "" "## Tasks" "" "| (planned) | here | — |" >>"$FR/docs/epics/007-e.md"
	out=$(cd "$FR" && nav frontier)
	has "$mode 40C a cross-workspace manifest is no childless row" "$out" '^epic      epic-006  Tasks in other, third → sp -C <repo> frontier; sp ledger done here once seen · no intent line$'
	has "$mode 40D a (planned) manifest is still childless" "$out" '^epic      epic-007  childless → /breakdown'
	out=$(cd "$FR" && nav ledger done epic-006 "seen in use there")
	hasnt "$mode 40E a done line takes it off" "$(cd "$FR" && nav frontier)" '^epic      epic-006'
	# adr-0009 amendment 2026-12-04: an unbuilt Plan is deferred or abandoned in the
	# plans ledger, and a parked Plan is not live for any Task it relates to.
	fm docs/tasks/020-t.md task-020 "direction-005"
	fm docs/tasks/021-t.md task-021 "direction-005"
	fm docs/plans/020-p.md plan-020 "task-020, task-021"
	out=$(cd "$FR" && nav ledger implemented task-021 "x")
	has "$mode 40F the refusal names the live Plan and the way out" "$out" 'task-021 has 1 live Plan(s) (plan-020): record each one (sp ledger implemented <plan> "N/N passed"), or sp ledger abandoned <plan> "<why>" for one that will not be built'
	out=$(cd "$FR" && nav ledger abandoned task-020 "dropped")
	has "$mode 40G a Plan under an abandoned Task still holds its other Task" "$(cd "$FR" && nav ledger implemented task-021 "x")" 'task-021 has 1 live Plan(s)'
	out=$(cd "$FR" && nav ledger abandoned plan-020 "its Task was dropped; never built")
	has "$mode 40H an abandoned Plan line, in the plans ledger" "$(cat "$FR/docs/plans/LEDGER.md")" '^- plan-020 — abandoned 2026-10-09 — its Task was dropped; never built$'
	out=$(cd "$FR" && nav ledger implemented task-021 "built in def5678")
	has "$mode 40I an abandoned Plan is not live: the Plan-less line is taken" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-021 — implemented 2026-10-09 — evidence: built in def5678$'
	out=$(cd "$FR" && nav frontier --awaiting)
	has "$mode 40J the Task awaits its effect" "$out" '^awaiting  task-021  awaiting an observed effect'
	hasnt "$mode 40K the abandoned Plan is no row" "$out" 'plan-020'
	has "$mode 40L tree shows the Plan's state" "$(cd "$FR" && nav tree plan-020)" '^tree      plan-020 .*\[abandoned 2026-10-09\]$'
	has "$mode 40M export derives it abandoned" "$(cd "$FR" && "$SP" export | tr -d ' \n')" '"id":"plan-020","kind":"plan"[^}]*"state":"abandoned"'
	fm docs/tasks/022-t.md task-022 "direction-005"
	fm docs/plans/022-p.md plan-022 "task-022"
	out=$(cd "$FR" && nav ledger deferred plan-022 "not this quarter")
	has "$mode 40N a deferred Plan line" "$(cat "$FR/docs/plans/LEDGER.md")" '^- plan-022 — deferred 2026-10-09 — not this quarter$'
	hasnt "$mode 40O a deferred Plan lifts no Task to in-progress" "$(cd "$FR" && "$SP" export | tr -d ' \n')" '"id":"task-022","kind":"task"[^}]*"state":"in-progress"'
	out=$(cd "$FR" && nav ledger reopened plan-022 "back on")
	has "$mode 40P reopened: the Plan is a row again" "$(cd "$FR" && nav frontier)" '^plan      plan-022  unimplemented'
	# adr-0009 amendment 2026-12-04 (products): a product Direction, product Epic or
	# Story takes the park lines in its own ledger under docs/product/, and parks
	# what is under it, the FW work engineered from its Stories included.
	out=$(cd "$FR" && nav frontier)
	has "$mode 40Q before: a Story and FW work under it are rows" "$out" '^story     story-001  unengineered'
	has "$mode 40Q2 before: FW work under story-002 is a row" "$out" '^resume    task-004  effect not achieved'
	out=$(cd "$FR" && nav ledger deferred product-direction-002 "parked until the engine is settled")
	has "$mode 40R a deferred product Direction line, in its own ledger" "$(cat "$FR/docs/product/directions/LEDGER.md")" '^- product-direction-002 — deferred 2026-10-09 — parked until the engine is settled$'
	out=$(cd "$FR" && nav frontier)
	hasnt "$mode 40S its Stories are off the rows" "$out" '^story     story-001'
	hasnt "$mode 40T and the FW work engineered from them" "$out" '^resume    task-004'
	has "$mode 40U an open product probe under it is still resume work" "$out" '^resume    probe-p'
	has "$mode 40V tree shows it" "$(cd "$FR" && nav tree product-direction-002)" '^tree      product-direction-002 .*\[deferred 2026-10-09\]$'
	has "$mode 40W export derives it deferred" "$(cd "$FR" && "$SP" export | tr -d ' \n')" '"id":"product-direction-002","kind":"product-direction"[^}]*"state":"deferred"'
	hasnt "$mode 40X a product ledger is no artifact" "$(cd "$FR" && nav check --all)" 'LEDGER'
	out=$(cd "$FR" && nav ledger reopened product-direction-002 "back on")
	has "$mode 40Y reopened: the Story is a row again" "$(cd "$FR" && nav frontier)" '^story     story-001  unengineered'
	out=$(cd "$FR" && nav ledger abandoned story-001 "will not be built")
	has "$mode 40Z an abandoned Story line, in the stories ledger" "$(cat "$FR/docs/product/stories/LEDGER.md")" '^- story-001 — abandoned 2026-10-09 — will not be built$'
	hasnt "$mode 40Z2 an abandoned Story is no row" "$(cd "$FR" && nav frontier)" '^story     story-001'
	out=$(cd "$FR" && nav ledger reopened story-001 "back on")
	fm docs/product/epics/001-pe.md product-epic-001 "product-direction-001"
	out=$(cd "$FR" && nav ledger deferred product-epic-001 "not this cycle")
	has "$mode 40Z3 a deferred product Epic line, in the epics ledger" "$(cat "$FR/docs/product/epics/LEDGER.md")" '^- product-epic-001 — deferred 2026-10-09 — not this cycle$'
	rm -f "$FR/docs/product/epics/001-pe.md"
	# adr-0009 amendment 2026-12-08: a Story whose Outcome was seen (here or by
	# another workspace's Task) takes a done line in the stories ledger.
	out=$(cd "$FR" && nav ledger done story-001 "met by other:task-103, operator Go")
	has "$mode 40Z4 a done Story line, in the stories ledger" "$(cat "$FR/docs/product/stories/LEDGER.md")" '^- story-001 — done 2026-10-09 — effect: met by other:task-103, operator Go$'
	hasnt "$mode 40Z5 a done Story is no row" "$(cd "$FR" && nav frontier)" '^story     story-001'
	has "$mode 40Z6 tree shows it" "$(cd "$FR" && nav tree story-001)" '^tree      story-001 .*\[done 2026-10-09\]$'
	has "$mode 40Z7 export derives it done" "$(cd "$FR" && "$SP" export | tr -d ' \n')" '"id":"story-001","kind":"story"[^}]*"state":"done"'
	has "$mode 40Z8 done still refuses a product Direction" "$(cd "$FR" && nav ledger done product-direction-002 "x")" 'done takes a direction, epic, task or story, and product-direction-002 is a product-direction'
	out=$(cd "$FR" && nav ledger reopened story-001 "back on")
	has "$mode 40Z9 reopened: the Story is a row again" "$(cd "$FR" && nav frontier)" '^story     story-001  unengineered'
}

# 41. export (task-034, adr-0010): one JSON document on stdout, outside the
# answer contract, checked by parsing it. On the frontier fixture, so each
# state below is one the frontier cases already pin.
export_tests() {
	command -v jq >/dev/null 2>&1 || { echo "== $mode 41 export skipped (no jq)"; return; }
	build_front
	J=$(cd "$FR" && "$SP" export 2>"$TMP/export.err"); st=$?
	printf '%s' "$J" | jq -e . >/dev/null 2>&1 && ok "$mode 41a one valid JSON document" || no "$mode 41a one valid JSON document" "$J"
	[ "$st" = 0 ] && [ ! -s "$TMP/export.err" ] && ok "$mode 41b exit 0, nothing on stderr" || no "$mode 41b exit 0, nothing on stderr" "exit $st: $(cat "$TMP/export.err")"
	has "$mode 41c no header: stdout starts with the document" "$(printf '%s\n' "$J" | sed -n 1p)" '^{"version":1,'
	jx() { printf '%s' "$J" | jq -r "$1" 2>&1; }
	a() { jx ".artifacts[] | select(.id == \"$1\") | $2"; }
	has "$mode 41d version 1, workspace root, no id" "$(jx '[.version, .workspace == "'"$FR"'", .root] | @tsv')" '^1	true	$'
	has "$mode 41e one entry per artifact" "$(jx '.artifacts | length')" '^23$'
	has "$mode 41f the fields of an entry" "$(jx '.artifacts[0] | keys_unsorted | join(",")')" '^id,kind,path,title,intent,relates,supersedes,superseded-by,state,ledger,frontier,request,blocked,last_checked$'
	has "$mode 41g a written status: is not state" "$(a task-001 '[.state, .frontier.class] | @tsv')" '^todo	unplanned$'
	has "$mode 41h every live Plan ledgered: implemented" "$(a task-002 .state)" '^implemented$'
	has "$mode 41i a done line, and the line itself" "$(a task-003 '[.state, .ledger] | @tsv')" '^done	task-003 — done 2026-10-13 — effect: seen$'
	has "$mode 41j effect not achieved stays implemented, a resume row" "$(a task-004 '[.state, .frontier.stage, .frontier.class] | @tsv')" '^implemented	resume	effect not achieved$'
	has "$mode 41k a Plan ledgered by path" "$(a plan-002 .state)" '^implemented$'
	has "$mode 41l superseded, with both edges as ids" "$(a direction-004 '[.state, (.["superseded-by"] | join(","))] | @tsv')" '^superseded	direction-005$'
	has "$mode 41m the successor names it" "$(a direction-005 '.supersedes | join(",")')" '^direction-004$'
	has "$mode 41n a probe is its status" "$(a probe-a '[.state, .frontier.skill] | @tsv') $(a probe-b .state)" '^open	bottom-up reconciled$'
	has "$mode 41o an open probe or live Plan below: in-progress" "$(a task-005 .state) $(a direction-003 .state)" '^in-progress in-progress$'
	has "$mode 41p intent, or null" "$(a direction-001 .intent) $(a epic-001 '[(.intent == null), .frontier.class] | @tsv')" '^Direction one is for the fixture\. true	childless$'
	has "$mode 41q relates as ids" "$(a plan-001 '.relates | join(",")')" '^task-002$'
	J=$(cd "$FR" && "$SP" export direction-003 2>&1)
	has "$mode 41r an id: it and what tree lists under it" "$(jx '[.root, (.artifacts | map(.id) | sort | join(","))] | @tsv')" '^direction-003	direction-003,plan-003,probe-a,probe-b,task-005$'
	out=$(cd "$FR" && "$SP" export nosuch 2>"$TMP/export.err"); st=$?
	[ "$st" != 0 ] && [ -z "$out" ] && ok "$mode 41s a failure: non-zero, stdout empty" || no "$mode 41s a failure: non-zero, stdout empty" "exit $st: $out"
	has "$mode 41t ... and stderr says what to do" "$(cat "$TMP/export.err")" 'nosuch names no doc: name it by kind-prefixed id'
	out=$(cd "$FR" && "$SP" export task-001 task-002 2>&1)
	has "$mode 41u export takes one argument" "$out" 'export takes one argument'
	# Another workspace is printed as written; an escaped title stays one string.
	fm docs/tasks/008-t.md task-008 "other:direction-001"
	mkfile "$FR/docs/tasks/009-t.md" <<'EOF'
---
id: task-009
title: a "quoted"	tab \ slash
created: 2026-10-13
relates: [direction-001]
---
EOF
	J=$(cd "$FR" && "$SP" export 2>&1)
	printf '%s' "$J" | jq -e . >/dev/null 2>&1 && ok "$mode 41v still valid with quotes, a tab, a backslash" || no "$mode 41v still valid with quotes, a tab, a backslash" "$J"
	has "$mode 41w another workspace as written" "$(a task-008 '.relates | join(",")')" '^other:direction-001$'
	has "$mode 41x the title round-trips" "$(a task-009 '.title | @json')" '^"a \\"quoted\\"\\ttab \\\\ slash"$'
	# A deferred Direction parks its structure: no frontier row under it.
	(cd "$FR" && "$SP" ledger deferred direction-003 "parked" >/dev/null 2>&1)
	J=$(cd "$FR" && "$SP" export 2>&1)
	has "$mode 41y deferred, and what it holds has no row" "$(a direction-003 .state) $(a plan-003 .frontier)" '^deferred null$'
}

# 42. requests (task-035, direction-006 amendment 2026-11-01): a ledger line that
# is no state, marked and first within its class on the frontier, carried by
# export; and the partly broken down Epic. On the frontier fixture.
request_tests() {
	build_front
	fm docs/tasks/011-t.md task-011 "epic-002"
	fm docs/adr/0001-a.md adr-0001 "direction-001"
	out=$(cd "$FR" && nav ledger requested task-011 "take it")
	has "$mode 42a a requested line, in the kind's own ledger" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-011 — requested 2026-10-09 — take it$'
	out=$(cd "$FR" && nav frontier)
	rows=$(printf '%s\n' "$out" | awk '$1 == "task" { print $2 }' | tr '\n' ' ')
	[ "$rows" = "task-011 task-001 " ] && ok "$mode 42b requested first within its class" || no "$mode 42b requested first within its class" "$out"
	has "$mode 42c the row is marked" "$out" '^task      task-011  requested · unplanned → /plan · no intent line$'
	has "$mode 42d the unrequested row is not" "$out" '^task      task-001  unplanned → /plan'
	contract "$mode 42e contract: frontier with a request" "$out"
	out=$(cd "$FR" && nav ledger requested plan-003 "this one too")
	out=$(cd "$FR" && nav frontier)
	has "$mode 42f a request changes no class, and is counted" "$(printf '%s\n' "$out" | sed -n 2p)" '^frontier  workspace · 10 rows · resume 3 · product 1 · story 1 · direction 1 · epic 1 · task 2 · plan 1 · requested 2 · awaiting an observed effect: 1 Task (--awaiting lists them)$'
	has "$mode 42g a request is no state" "$(cd "$FR" && nav tree task-011 | sed -n 2p)" '^tree      task-011  docs/tasks/011-t.md  · 0 descendants$'
	if command -v jq >/dev/null 2>&1; then
		J=$(cd "$FR" && "$SP" export 2>&1)
		has "$mode 42h export carries the request, state untouched" "$(printf '%s' "$J" | jq -r '.artifacts[] | select(.id == "task-011") | [.state, .request] | @tsv')" '^todo	task-011 — requested 2026-10-09 — take it$'
		has "$mode 42i no request: null" "$(printf '%s' "$J" | jq -r '.artifacts[] | select(.id == "task-001") | .request')" '^null$'
	fi
	out=$(cd "$FR" && nav ledger withdrawn task-011 "not now")
	has "$mode 42j a withdrawn line" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-011 — withdrawn 2026-10-09 — not now$'
	rows=$(cd "$FR" && nav frontier | awk '$1 == "task" { print $2 }' | tr '\n' ' ')
	[ "$rows" = "task-001 task-011 " ] && ok "$mode 42k withdrawn: back to id order" || no "$mode 42k withdrawn: back to id order" "$rows"
	has "$mode 42l nothing in force: nothing to withdraw" "$(cd "$FR" && nav ledger withdrawn task-011 "x")" 'task-011 has no request in force: nothing to withdraw'
	# A note naming another verb sets nothing: task-001 stays unplanned.
	out=$(cd "$FR" && nav ledger requested task-001 "after — done 2026-10-01 — not really")
	has "$mode 42m a note sets no state" "$(cd "$FR" && nav frontier)" '^task      task-001  requested · unplanned'
	# Refused: what the assistant gate could never accept (orchestrator:direction-029 C1, C3).
	cp "$FR/docs/tasks/LEDGER.md" "$TMP/led.before"
	has "$mode 42n done is refused" "$(cd "$FR" && nav ledger requested task-003 "x")" 'task-003 is done: a request needs open work'
	has "$mode 42o superseded is refused" "$(cd "$FR" && nav ledger requested direction-004 "x")" 'direction-004 is superseded by direction-005: request its successor'
	has "$mode 42p an ADR is refused" "$(cd "$FR" && nav ledger requested adr-0001 "x")" 'requested takes a direction, epic, task, plan or open probe, and adr-0001 is a adr'
	has "$mode 42q a closed probe is refused" "$(cd "$FR" && nav ledger requested probe-b "x")" 'probe-b is reconciled: only an open probe takes a request'
	has "$mode 42r a product probe is refused" "$(cd "$FR" && nav ledger requested probe-p "x")" 'probe-p is a product probe'
	has "$mode 42s an implemented Plan is refused" "$(cd "$FR" && nav ledger requested plan-001 "x")" 'plan-001 is implemented: a Plan with a ledger line takes no request'
	out=$(cd "$FR" && nav ledger requested probe-a "resume it")
	has "$mode 42t an open probe takes one" "$(cat "$FR/docs/probes/LEDGER.md")" '^- probe-a — requested 2026-10-09 — resume it$'
	(cd "$FR" && nav ledger deferred direction-003 "parked" >/dev/null)
	has "$mode 42u deferred is refused" "$(cd "$FR" && nav ledger requested direction-003 "x")" 'direction-003 is deferred: a request needs open work'
	has "$mode 42v parked below a deferral is refused" "$(cd "$FR" && nav ledger requested task-005 "x")" 'task-005 sits under a deferred or abandoned artifact'
	cmp -s "$FR/docs/tasks/LEDGER.md" "$TMP/led.before" && ok "$mode 42w a refusal writes nothing" || no "$mode 42w a refusal writes nothing" "$(diff "$TMP/led.before" "$FR/docs/tasks/LEDGER.md")"
	# A request with no row waits, on its own line.
	out=$(cd "$FR" && nav ledger requested epic-002 "finish it")
	out=$(cd "$FR" && nav frontier)
	has "$mode 42x a request with no row: one line, what to do" "$out" '^requested 2 with no frontier row (first: epic-002): sp tree epic-002 shows why; withdraw it, or request what is open under it$'
	# A minted Epic with (planned) rows in its Tasks manifest is partly broken down.
	printf '%s\n' "" "## Tasks" "" "| Task | Depends on |" "|---|---|" "| task-002 | — |" "| (planned) — the next one | task-002 |" "" "## Sequencing" "" "| (planned) | not a manifest row |" >>"$FR/docs/epics/002-e.md"
	out=$(cd "$FR" && nav frontier)
	has "$mode 42y a minted Epic with (planned) rows is a row" "$out" '^epic      epic-002  requested · partly broken down → /breakdown'
	has "$mode 42z its request has a row; the parked plan-003 still waits" "$out" '^requested 1 with no frontier row (first: plan-003)'
	sed -i.bak 's/^| (planned) — the next one | task-002 |$/| task-011 | task-002 |/' "$FR/docs/epics/002-e.md"
	hasnt "$mode 42A all minted: no row; a (planned) outside Tasks is no manifest row" "$(cd "$FR" && nav frontier)" '^epic      epic-002'
	fm docs/epics/008-e.md epic-008 "direction-003"
	printf '%s\n' "" "## Tasks" "" "| other:task-001 | other | — |" "| (planned) | other | — |" >>"$FR/docs/epics/008-e.md"
	(cd "$FR" && nav ledger reopened direction-003 "back" >/dev/null)
	has "$mode 42B minted elsewhere, (planned) here: partly broken down" "$(cd "$FR" && nav frontier)" '^epic      epic-008  partly broken down → /breakdown'
}

# 43. blocks (overseer:adr-0003, overseer:task-013): a ledger line that is no
# state; a blocked artifact leaves its class for the blocked rows, first, with
# its question; a later unblocked line clears it; export carries it. On the
# frontier fixture.
block_tests() {
	build_front
	fm docs/tasks/011-t.md task-011 "epic-002"
	fm docs/adr/0001-a.md adr-0001 "direction-001"
	out=$(cd "$FR" && nav ledger blocked task-011 "which key? — probe-a")
	has "$mode 43a a blocked line, in the kind's own ledger" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-011 — blocked 2026-10-09 — which key? — probe-a$'
	out=$(cd "$FR" && nav frontier)
	has "$mode 43b the blocked row, first, with its question" "$(printf '%s\n' "$out" | grep -v '^\(sp \|frontier\|parked\|unsure\|then\|requested\)' | sed -n 1p)" '^blocked   task-011  blocked → the operator: bottom-up, then sp ledger unblocked · which key? — probe-a$'
	hasnt "$mode 43c it leaves its own class" "$out" '^task      task-011'
	has "$mode 43d counted first on the summary" "$(printf '%s\n' "$out" | sed -n 2p)" '^frontier  workspace · [0-9]* rows · blocked 1 · resume'
	contract "$mode 43e contract: frontier with a block" "$out"
	has "$mode 43f a second block is refused" "$(cd "$FR" && nav ledger blocked task-011 "again")" 'task-011 is already blocked: unblock it first'
	has "$mode 43g a block needs its question" "$(cd "$FR" && nav ledger blocked task-001 " ")" 'ledger needs a verb, an id and a text\|blocked needs the question'
	has "$mode 43h done is refused" "$(cd "$FR" && nav ledger blocked task-003 "x")" 'task-003 is done: a block needs open work'
	has "$mode 43i an ADR is refused" "$(cd "$FR" && nav ledger blocked adr-0001 "x")" 'blocked takes a direction, epic, task, plan or open probe, and adr-0001 is a adr'
	has "$mode 43j a closed probe is refused" "$(cd "$FR" && nav ledger blocked probe-b "x")" 'probe-b is reconciled: only an open probe takes a block'
	has "$mode 43k nothing in force: nothing to unblock" "$(cd "$FR" && nav ledger unblocked task-001 "x")" 'task-001 has no block in force: nothing to unblock'
	# A note naming the verb sets nothing.
	(cd "$FR" && nav ledger requested task-001 "after — blocked 2026-10-01 — not really" >/dev/null)
	has "$mode 43l a note sets no block" "$(cd "$FR" && nav frontier)" '^task      task-001  requested · unplanned'
	if command -v jq >/dev/null 2>&1; then
		J=$(cd "$FR" && "$SP" export 2>&1)
		has "$mode 43m export carries the block, state untouched" "$(printf '%s' "$J" | jq -r '.artifacts[] | select(.id == "task-011") | [.state, .frontier.class, .blocked] | @tsv')" '^todo	blocked	task-011 — blocked 2026-10-09 — which key? — probe-a$'
		has "$mode 43n no block: null" "$(printf '%s' "$J" | jq -r '.artifacts[] | select(.id == "task-001") | .blocked')" '^null$'
	fi
	out=$(cd "$FR" && nav ledger blocked probe-a "resume when?")
	has "$mode 43o an open probe takes one" "$(cd "$FR" && nav frontier)" '^blocked   probe-a  blocked → '
	out=$(cd "$FR" && nav ledger unblocked task-011 "use the P1 key")
	has "$mode 43p an unblocked line" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-011 — unblocked 2026-10-09 — use the P1 key$'
	out=$(cd "$FR" && nav frontier)
	has "$mode 43q unblocked: back in its class" "$out" '^task      task-011  unplanned → /plan'
	hasnt "$mode 43r and off the blocked rows" "$out" '^blocked   task-011'
	out=$(cd "$FR" && nav ledger blocked task-011 "again later")
	has "$mode 43s it can be blocked again" "$(cd "$FR" && nav frontier)" '^blocked   task-011  .* · again later$'
}

# 44. looks (adr-0013, task-038): sp ledger checked records a look that saw
# nothing yet. No state; only an awaiting Task takes it; the awaiting rows go to
# observe, never checked first, then the oldest look; export carries the date.
# On the frontier fixture: task-002 awaits through plan-001.
check_tests() {
	build_front
	fm docs/tasks/011-t.md task-011 "epic-002"
	(cd "$FR" && nav ledger implemented task-001 "built in abc123" >/dev/null)
	out=$(cd "$FR" && nav ledger checked task-001 "looked at the log; no run yet")
	has "$mode 44a a checked line, in the tasks ledger" "$(cat "$FR/docs/tasks/LEDGER.md")" '^- task-001 — checked 2026-10-09 — looked at the log; no run yet$'
	out=$(cd "$FR" && nav frontier --awaiting)
	rows=$(printf '%s\n' "$out" | awk '$1 == "awaiting" { print $2 }' | tr '\n' ' ')
	[ "$rows" = "task-002 task-001 " ] && ok "$mode 44b never checked first" || no "$mode 44b never checked first" "$out"
	has "$mode 44c the row routes to observe and shows its look" "$out" '^awaiting  task-001  awaiting an observed effect · checked 2026-10-09 → observe · '
	has "$mode 44d an unchecked row has no date" "$out" '^awaiting  task-002  awaiting an observed effect → observe · '
	has "$mode 44e a look is no state: still awaiting, still counted" "$(printf '%s\n' "$out" | sed -n 2p)" 'awaiting an observed effect: 2 Tasks$'
	contract "$mode 44f contract: frontier --awaiting with a look" "$out"
	(cd "$FR" && SP_TODAY=2026-10-11 nav ledger checked task-002 "looked at the store; empty" >/dev/null)
	(cd "$FR" && SP_TODAY=2026-10-12 nav ledger checked task-001 "looked again; still nothing" >/dev/null)
	rows=$(cd "$FR" && nav frontier --awaiting | awk '$1 == "awaiting" { print $2 }' | tr '\n' ' ')
	[ "$rows" = "task-002 task-001 " ] && ok "$mode 44g then the oldest look, the latest line per Task" || no "$mode 44g then the oldest look, the latest line per Task" "$rows"
	(cd "$FR" && SP_TODAY=2026-10-13 nav ledger checked task-002 "and again" >/dev/null)
	rows=$(cd "$FR" && nav frontier --awaiting | awk '$1 == "awaiting" { print $2 }' | tr '\n' ' ')
	[ "$rows" = "task-001 task-002 " ] && ok "$mode 44h a newer look sorts later" || no "$mode 44h a newer look sorts later" "$rows"
	if command -v jq >/dev/null 2>&1; then
		J=$(cd "$FR" && "$SP" export 2>&1)
		has "$mode 44i export carries last_checked, state untouched" "$(printf '%s' "$J" | jq -r '.artifacts[] | select(.id == "task-002") | [.state, .frontier.skill, .last_checked] | @tsv')" '^implemented	observe	2026-10-13$'
		has "$mode 44j never checked: null" "$(printf '%s' "$J" | jq -r '.artifacts[] | select(.id == "task-011") | .last_checked')" '^null$'
	fi
	# Refused: anything not awaiting, and a look with nothing said.
	cp "$FR/docs/tasks/LEDGER.md" "$TMP/led.before"
	has "$mode 44k a done Task is refused" "$(cd "$FR" && nav ledger checked task-003 "x")" 'task-003 is done: its effect was seen'
	has "$mode 44l an unbuilt Task is refused" "$(cd "$FR" && nav ledger checked task-011 "x")" 'task-011 is todo: a look needs a built Task'
	has "$mode 44m effect not achieved is refused" "$(cd "$FR" && nav ledger checked task-004 "x")" 'task-004 is implemented but not awaiting'
	has "$mode 44n a Plan is refused" "$(cd "$FR" && nav ledger checked plan-001 "x")" 'checked takes a task awaiting an observed effect, and plan-001 is a plan'
	has "$mode 44o a look needs its text" "$(cd "$FR" && nav ledger checked task-002 " ")" 'ledger needs a verb, an id and a text\|checked needs what was looked at'
	cmp -s "$FR/docs/tasks/LEDGER.md" "$TMP/led.before" && ok "$mode 44p a refusal writes nothing" || no "$mode 44p a refusal writes nothing" "$(diff "$TMP/led.before" "$FR/docs/tasks/LEDGER.md")"
	# A note naming a state verb sets nothing; a later done wins over a look.
	(cd "$FR" && nav ledger checked task-001 "looked — done 2026-10-01 — not really" >/dev/null)
	has "$mode 44q a note sets no state" "$(cd "$FR" && nav frontier --awaiting)" '^awaiting  task-001  '
	(cd "$FR" && nav ledger done task-001 "effect: the run log shows it, 2026-10-14" >/dev/null)
	out=$(cd "$FR" && nav frontier --awaiting)
	hasnt "$mode 44r a later done wins over the look" "$out" '^awaiting  task-001'
	has "$mode 44s and a done Task takes no further look" "$(cd "$FR" && nav ledger checked task-001 "x")" 'task-001 is done'
}

run_mode() { # run_mode <name> <SP_CTAGS> <SP_YQ> <SP_MDQ>
	mode=$1
	export SP_CTAGS="$2" SP_YQ="${3:-}" SP_MDQ="${4:-}"
	echo "== mode: $mode"
	build
	nav() { "$SP" "$@" 2>&1; }

	# 1. Both directions.
	out=$(cd "$R" && nav def Session.refresh)
	has "$mode 1a def finds the method" "$out" 'src/auth/session.py:2'
	out=$(cd "$R" && nav docs Session.refresh)
	has "$mode 1b docs finds the ADR" "$out" 'on-match  docs/adr/0002-new.md'
	has "$mode 1c docs finds the Task" "$out" 'on-match  docs/tasks/001-t.md'

	# 2. Several mentions on one line.
	for s in Session.refresh build_index helper_unique_fn; do
		out=$(cd "$R" && nav docs "$s")
		has "$mode 2 one-line mention $s" "$out" 'docs/tasks/001-t.md  *L7'
	done

	# 3. Sealed docs are lookup-only; --sealed lists them.
	out=$(cd "$R" && nav docs Session.refresh)
	hasnt "$mode 3a ledgered plan not on-match" "$out" 'on-match  docs/plans/001-p.md'
	hasnt "$mode 3b reconciled probe not on-match" "$out" 'on-match  docs/probes/probe-a.md'
	hasnt "$mode 3c superseded ADR not on-match" "$out" 'on-match  docs/adr/0001-old.md'
	hasnt "$mode 3d research not on-match" "$out" 'on-match  docs/knowledge/notes.md'
	has "$mode 3e unledgered plan is live" "$out" 'on-match  docs/plans/002-q.md'
	has "$mode 3f open probe is live" "$out" 'on-match  docs/probes/probe-b.md'
	has "$mode 3g lookup count" "$out" 'lookup    4 links in 4 sealed'
	out=$(cd "$R" && nav docs Session.refresh --sealed)
	has "$mode 3h --sealed lists them" "$out" 'lookup    docs/adr/0001-old.md'

	# 4. A Direction named in a later Direction's supersedes stays live (F20).
	out=$(cd "$R" && nav docs build_index)
	has "$mode 4 superseded Direction stays live" "$out" 'on-match  docs/directions/001-a.md'

	# 5. A live ADR points at what it superseded (F21).
	out=$(cd "$R" && nav docs Session.refresh)
	has "$mode 5 supersedes pointer" "$out" 'supersedes docs/adr/0001-old.md (lookup)'

	# 6. Lazy regeneration.
	out=$(cd "$R" && nav docs build_index)
	hasnt "$mode 6a no change, no regeneration" "$out" 'regenerated'
	sleep 1
	echo "More on \`build_index\`." >>"$R/docs/directions/002-b.md"
	out=$(cd "$R" && nav docs build_index)
	has "$mode 6b edit regenerates" "$out" 'regenerated'
	has "$mode 6c edit is seen" "$out" 'on-match  docs/directions/002-b.md'
	printf 'See `build_index`.\n' >"$R/docs/tasks/003-new.md"
	out=$(cd "$R" && nav docs build_index)
	has "$mode 6d add regenerates and is seen" "$out" 'on-match  docs/tasks/003-new.md'
	git -C "$R" add docs/tasks/003-new.md
	git -C "$R" mv docs/tasks/003-new.md docs/tasks/004-moved.md
	out=$(cd "$R" && nav docs build_index)
	has "$mode 6e rename is seen" "$out" 'on-match  docs/tasks/004-moved.md'
	hasnt "$mode 6f old name gone" "$out" 'docs/tasks/003-new.md'
	git -C "$R" rm -q -f docs/tasks/004-moved.md >/dev/null
	out=$(cd "$R" && nav docs build_index)
	has "$mode 6g delete regenerates" "$out" 'regenerated'
	hasnt "$mode 6h deleted doc gone" "$out" 'docs/tasks/004-moved.md'

	# 7. Workspace from the queried path, never cwd; refuse and list otherwise.
	out=$(cd "$TMP" && nav file repo/src/auth/session.py)
	has "$mode 7a path resolves the workspace" "$out" "· $R ·"
	has "$mode 7b file lists its definitions" "$out" 'refresh'
	has "$mode 7c file finds its docs" "$out" 'on-match  docs/tasks/001-t.md'
	out=$(cd "$TMP" && nav def Session.refresh)
	st=$(cd "$TMP" && "$SP" def Session.refresh >/dev/null 2>&1; echo $?)
	[ "$st" = 3 ] && ok "$mode 7d path-less outside a repo exits 3" || no "$mode 7d path-less outside a repo exits 3" "status $st"
	has "$mode 7e lists the candidate" "$out" "$R"
	out=$(cd "$TMP" && nav -C repo docs build_index)
	has "$mode 7f -C names the workspace" "$out" "· $R ·"

	# 8. Every query answers; the grep layer says so.
	for qa in "def build_index" "docs build_index" "module src" "file src/util.sh" "unresolved"; do
		# shellcheck disable=SC2086
		out=$(cd "$R" && nav $qa)
		if [ "$mode" = grep ]; then has "$mode 8 '$qa' answers via grep" "$out" '· grep · awk'
		else hasnt "$mode 8 '$qa' answers via ctags" "$out" '· grep · awk'; fi
	done
	out=$(cd "$R" && nav module src)
	has "$mode 8a module lists defs" "$out" 'defs      src/'
	has "$mode 8b module finds docs" "$out" 'on-match  docs/tasks/001-t.md'
	# A heredoc terminator delimits text; it defines nothing.
	hasnt "$mode 8c module lists no heredoc terminator" "$out" 'USAGE'
	has "$mode 8d module still lists the function" "$out" 'defs      src/util.sh  (3): build_index, start, usage$'
	out=$(cd "$R" && nav file src/util.sh)
	hasnt "$mode 8e file lists no heredoc terminator" "$out" 'USAGE'
	out=$(cd "$R" && nav def USAGE)
	hasnt "$mode 8f def finds no heredoc terminator" "$out" '^def       src/util.sh'

	# 9. Unresolved: removed symbols listed, code literals not.
	out=$(cd "$R" && nav unresolved)
	has "$mode 9a removed symbol listed" "$out" 'removed_symbol_xyz'
	hasnt "$mode 9b code literal not listed" "$out" 'launch_event_name'
	hasnt "$mode 9c defined symbol not listed" "$out" '  build_index$'

	# 9s. Search: a text search by state. A sealed doc is counted, and listed
	# only with --sealed.
	out=$(cd "$R" && nav search 'still on')
	has "$mode 9s1 search lists a live doc, any case" "$out" '^match     docs/probes/probe-b.md  1 line  L5: Still on'
	has "$mode 9s2 search ends with the next step" "$out" '^then      sp outline'
	out=$(cd "$R" && nav search 'Found .Session.refresh. slow')
	has "$mode 9s3 a closed probe is counted" "$out" "^search    no live doc matches .* · 1 line more in 1 sealed doc (--sealed adds them)\$"
	hasnt "$mode 9s4 ... and not listed" "$out" 'probe-a.md'
	out=$(cd "$R" && nav search 'Found .Session.refresh. slow' --sealed)
	has "$mode 9s5 --sealed lists it" "$out" '^sealed    docs/probes/probe-a.md  1 line  L5: Found'
	out=$(cd "$R" && nav search 'zz_no_such_text')
	has "$mode 9s6 no match says so" "$out" "^search    no live doc matches 'zz_no_such_text'\$"
	out=$(cd "$R" && nav search 'a(b' 2>&1); st=$?
	has "$mode 9s7 a bad pattern is refused" "$out" 'grep refused this one: a(b'
	[ "$st" = 2 ] && ok "$mode 9s8 ... and exits 2" || no "$mode 9s8 ... and exits 2" "exit $st"
	out=$(cd "$R" && nav search 2>&1)
	has "$mode 9s9 search needs a pattern" "$out" 'search needs a pattern'

	# 10. Intent trace.
	out=$(cd "$R" && nav trace docs/tasks/001-t.md)
	has "$mode 10a task intent" "$out" 'docs/tasks/001-t.md: Task T intent.'
	has "$mode 10b skips the ADR parent" "$out" 'docs/epics/001-e.md: Epic E intent.'
	has "$mode 10c reaches the Direction" "$out" 'docs/directions/002-b.md: Direction B intent.'
	out=$(cd "$R" && nav trace docs/tasks/002-noint.md)
	has "$mode 10d gap reported, title as stand-in" "$out" 'no intent line · (title) No intent here'
	has "$mode 10e broken link reported" "$out" 'broken link: docs/missing/404.md'

	# 11. Budget is reported, never enforced.
	out=$(cd "$R" && nav --budget 100 docs Session.refresh)
	st=$(cd "$R" && "$SP" --budget 100 docs Session.refresh >/dev/null 2>&1; echo $?)
	has "$mode 11a over share says trim" "$out" 'over share: trim on-match'
	[ "$st" = 0 ] && ok "$mode 11b exit 0 over budget" || no "$mode 11b exit 0 over budget" "status $st"
	has "$mode 11c always tier" "$out" 'always    docs/handbook/index.md'
	out=$(cd "$R" && AGENT_CONTEXT_TOKENS= "$SP" docs Session.refresh 2>&1)
	has "$mode 11d unset budget reports sizes" "$out" 'budget    unset'
	# Sessions pipe nav through `| head`: the summary must come before docs and defs.
	out=$(cd "$R" && nav --budget 100 file src/auth/session.py | sed -n 2p)
	has "$mode 11e budget is the line after the header" "$out" '^budget    '
	out=$(cd "$R" && nav --budget 100 file src/auth/session.py | tail -n 1)
	has "$mode 11f file defs come last" "$out" '^def       '

	# 22. Handbook entries in the answer are counted once each, against 1/4 of the share.
	out=$(cd "$R" && AGENT_CONTEXT_TOKENS= "$SP" docs Session.refresh 2>&1)
	has "$mode 22a one entry, three lines" "$out" '^handbook  1 entries matched in 1 files.*no size trigger'
	out=$(cd "$R" && nav --budget 100 docs Session.refresh)
	has "$mode 22b over the handbook share" "$out" '^handbook  1 entries.* of 2 tok (1/4 of share) · over: cut test due at close'
	out=$(cd "$R" && nav --budget 1000000 --role top-down file src/auth/session.py)
	has "$mode 22c within, top-down share" "$out" '^handbook  1 entries.* of 50000 tok (1/4 of share) · within'
	out=$(cd "$R" && nav --budget 1000000 module src)
	has "$mode 22d module counts both entries" "$out" '^handbook  2 entries matched in 1 files'
	out=$(cd "$R" && nav --budget 1000000 file src/consts.py)
	hasnt "$mode 22e no handbook link, no line" "$out" '^handbook'

	# 14-21. Links only on evidence (Plan 003).
	out=$(cd "$R" && nav docs refresh --unlinked)
	has "$mode 14a bare ambiguous name listed as unlinked" "$out" 'docs/tasks/005-classes.md:1  refresh  (ambiguous)'
	has "$mode 14b unlinked count line" "$out" '^unlinked  [0-9]* mentions of refresh'
	out=$(cd "$R" && nav file src/cache.py)
	has "$mode 15 hint anchors to the hinted file" "$out" 'docs/tasks/005-classes.md  *L2  *(1) anchored'
	out=$(cd "$R" && nav file src/auth/session.py)
	hasnt "$mode 16a hint miss links nowhere" "$out" 'docs/tasks/005-classes.md'
	out=$(cd "$R" && nav docs _conn --unlinked)
	has "$mode 16b hint miss is a reason" "$out" '(hint-miss)'
	out=$(cd "$R" && nav docs start --unlinked)
	has "$mode 17a plain word not linked" "$out" 'on-match  none'
	has "$mode 17b plain word is a reason" "$out" '(plain-word)'
	out=$(cd "$R" && nav docs only_in_tests_helper --unlinked)
	has "$mode 18a test-only not linked" "$out" 'on-match  none'
	has "$mode 18b test-only is a reason" "$out" '(test-only)'
	out=$(cd "$R" && nav file tests/test_rig.py)
	hasnt "$mode 18c qualified name never anchors in a test file" "$out" 'docs/tasks/005-classes.md'
	out=$(cd "$R" && nav docs helper_unique_fn --unlinked)
	has "$mode 18d a directory is not a module qualifier" "$out" 'src.helper_unique_fn  (ambiguous)'
	out=$(cd "$R" && nav file src/util.sh)
	has "$mode 19a code citation links the ADR" "$out" 'on-match  docs/adr/0002-new.md.*cited'
	has "$mode 19b cited superseded ADR is lookup" "$out" 'lookup    1 links in 1 sealed'
	for pair in "build_index src/util.sh" "Session.refresh src/auth/session.py" "helper_unique_fn src/auth/session.py"; do
		set -- $pair
		a=$(cd "$R" && nav docs "$1" | awk '$1 == "on-match" && $2 != "none" { print $2 }' | sort)
		b=$(cd "$R" && nav file "$2" | awk '$1 == "on-match" && $2 != "none" { print $2 }' | sort)
		missing=$(printf '%s\n' "$a" | while read -r d; do [ -z "$d" ] || printf '%s\n' "$b" | grep -qxF "$d" || echo "$d"; done)
		[ -z "$missing" ] && ok "$mode 20 symmetry docs $1 within file $2" || no "$mode 20 symmetry docs $1 within file $2" "$missing"
	done
	out=$(cd "$R" && nav docs Session.refresh)
	hasnt "$mode 21 dotted query stays in its class" "$out" 'docs/tasks/005-classes.md'

	# 23. A file with no definitions and no linked docs still answers (F44).
	out=$(cd "$R" && nav file docs/directions/001-a.md 2>&1) && ok "$mode 23a file with nothing linked exits 0" || no "$mode 23a file with nothing linked exits 0" "$out"
	has "$mode 23b and prints its budget line" "$out" '^budget    '

	# 24. A product decision id: its row, what supersedes it, and the docs that
	# cite it by anchor; a bare id is not a link (Task 020, F46).
	out=$(cd "$R" && nav docs D-002)
	has "$mode 24a row and status" "$out" '^product   D-002  docs/PRODUCT.md:6  current'
	has "$mode 24b anchor citation links" "$out" 'on-match  docs/product/stories/001-s.md  *L4,6  *(2) product'
	hasnt "$mode 24c bare id in research is not a link" "$out" 'lab.md'
	out=$(cd "$R" && nav docs D-001)
	has "$mode 24d superseded row names its successor" "$out" '^product   D-001  docs/PRODUCT.md:5  superseded by D-002'
	has "$mode 24e resolved product probe is lookup" "$out" 'lookup    1 links in 1 sealed'
	out=$(cd "$R" && nav docs X-001)
	has "$mode 24f exclusion row" "$out" '^product   X-001  docs/PRODUCT.md:8  current'
	out=$(cd "$R" && nav docs D-009)
	has "$mode 24g unknown id says so" "$out" '^product   D-009  not in docs/PRODUCT.md'

	# 25. Field shapes (probe-2026-10-09-nav-in-field-use).
	out=$(cd "$R" && nav docs prose_sup_fn)
	hasnt "$mode 25a prose after a supersedes link is not a link" "$out" 'supersedes (rules'
	has "$mode 25b the link itself is kept" "$out" 'supersedes docs/adr/0010-before.md (lookup)'
	hasnt "$mode 25c an ADR superseded with a note is sealed" "$out" 'on-match  docs/adr/0010-before.md'
	out=$(cd "$R" && nav trace docs/plans/007-p.md)
	has "$mode 25d a short id with a Task, an Epic and a Direction above is not ranked" "$out" '^trace     ambiguous link: 007 (docs/directions/007-d.md docs/tasks/007-t.md docs/epics/007-e.md)$'
	out=$(cd "$R" && nav trace docs/tasks/007-t.md)
	has "$mode 25e the Task resolves to its Epic" "$out" 'trace     epic-007: E seven$'
	has "$mode 25f short id resolves Epic -> Direction" "$out" 'trace     007: D seven$'
	hasnt "$mode 25f2 a quoted id is shown unquoted" "$out" '"'
	hasnt "$mode 25g adr- ids are skipped" "$out" 'Before'
	out=$(cd "$R" && nav trace 007)
	has "$mode 25h a bare shared id is ambiguous, not picked" "$out" '^trace     ambiguous link: 007 (docs/directions/007-d.md docs/plans/007-p.md docs/tasks/007-t.md docs/epics/007-e.md)'
	out=$(cd "$R" && nav trace epic-007)
	has "$mode 25i a unique short id resolves" "$out" 'trace     epic-007: E seven$'
	out=$(cd "$R" && nav file tools/extra.py)
	has "$mode 25j a ## handbook entry is counted" "$out" '^handbook  1 entries matched in 1 files'

	# 26. One resolver: kind-prefixed ids, then paths, then legacy short ids (Task 022).
	out=$(cd "$R" && nav trace task-030)
	has "$mode 26a a kind-prefixed id resolves through id:" "$out" '^trace     task-030: T thirty.'
	has "$mode 26b probes are not parents" "$out" '^trace     epic-030: E thirty.'
	has "$mode 26c the trace reaches the Direction" "$out" '^trace     direction-030: D thirty.'
	hasnt "$mode 26d a same-tier predecessor is not a parent" "$out" 'Direction B intent'
	out=$(cd "$R" && nav trace plan-030)
	has "$mode 26e kind dir + number when no id: matches" "$out" '^trace     docs/tasks/031-x.md: T thirty-one.'
	out=$(cd "$R" && nav trace task-032)
	has "$mode 26f two files with one number are ambiguous" "$out" '^trace     ambiguous link: task-032 (docs/tasks/032-a.md docs/tasks/032-b.md)'
	out=$(cd "$R" && nav trace direction-031)
	hasnt "$mode 26h an id shared only by non-parents is passed over" "$out" 'ambiguous'
	out=$(cd "$R" && nav trace docs/directions/030-d.md)
	has "$mode 26g a path still resolves" "$out" '^trace     direction-030: D thirty.'
	# A root that names no doc is a miss, said as show says it; a broken link
	# further up stays a trace row (10e).
	out=$(cd "$R" && nav trace task-099 2>&1) && no "$mode 26i a missing root exits 2" "$out" || ok "$mode 26i a missing root exits 2"
	has "$mode 26j a missing root names the highest of its kind" "$out" '^sp: task-099 names no doc: the highest task here is task-0'
	hasnt "$mode 26k a missing root is no broken link" "$out" 'broken link'
	# A link into another workspace is not followed, and is not broken.
	out=$(cd "$R" && nav trace task-044)
	has "$mode 26p another workspace is said, not followed" "$out" '^trace     another workspace: other/docs/tasks/001-x.md (not followed)$'
	hasnt "$mode 26q another workspace is no broken link" "$out" 'broken link'
	printf -- '---\nid: task-092\ntitle: "T092"\nintent: T ninety-two.\nrelates: ["orchestrator:probe-x", epic-030]\n---\n' | mkfile "$R/docs/tasks/092-out.md"
	out=$(cd "$R" && nav trace task-092)
	has "$mode 26r a probe in another workspace is passed over" "$out" '^trace     epic-030: E thirty.'
	rm "$R/docs/tasks/092-out.md"
	# file takes a path; an id gets the path to use, or the miss.
	out=$(cd "$R" && nav file task-030 2>&1) && no "$mode 26l file on an id exits 2" "$out" || ok "$mode 26l file on an id exits 2"
	has "$mode 26m file on an id names its path" "$out" '^sp: file takes a path: sp file docs/tasks/030-'
	out=$(cd "$R" && nav file task-099 2>&1)
	has "$mode 26n file on a missing id says so" "$out" '^sp: task-099 names no doc: the highest task here is task-0'
	out=$(cd "$R" && nav file src/none.py 2>&1)
	has "$mode 26o file on a missing path says so" "$out" '^sp: no such file in .*: src/none.py$'

	# 27. Sealing is the union of both edges and the legacy status (ADR 0005).
	out=$(cd "$R" && nav docs kp_fn)
	hasnt "$mode 27a sealed by a kind-prefixed supersedes" "$out" 'on-match  docs/adr/0020-k.md'
	has "$mode 27b the successor points at it" "$out" 'supersedes docs/adr/0020-k.md (lookup)'
	out=$(cd "$R" && nav docs own_fn)
	hasnt "$mode 27c sealed by its own superseded-by" "$out" 'on-match  docs/adr/0022-own.md'
	has "$mode 27d the backward edge draws the pointer" "$out" 'supersedes docs/adr/0022-own.md (lookup)'
	out=$(cd "$R" && nav docs legacy_fn)
	hasnt "$mode 27e sealed by a legacy status" "$out" 'on-match  docs/adr/0024-legacy.md'
	has "$mode 27f the successor named in the status points at it" "$out" 'supersedes docs/adr/0024-legacy.md (lookup)'

	# 28. The alias, and the header naming the tools that ran.
	out=$(cd "$R" && "$NAV" trace task-030 2>&1)
	has "$mode 28a nav still answers read verbs" "$out" '^trace     task-030: T thirty.'
	out=$(cd "$R" && "$NAV" new task x 2>&1)
	has "$mode 28b nav refuses other verbs and names sp" "$out" 'run sp new'
	out=$(cd "$R" && nav def build_index | head -n 1)
	if [ "$mode" = grep ]; then has "$mode 28c header names grep and awk" "$out" '^sp def build_index · .* · grep · awk'
	else has "$mode 28c header names ctags and awk" "$out" '^sp def build_index · .* · ctags · awk'; fi

	# 29. Output contract on every default answer (Direction 004 Constraint 9).
	out=$(cd "$R" && nav file tools/big.py)
	has "$mode 29a file caps its definitions" "$out" '^def       +[0-9]* more'
	for qa in "def build_index" "def Session.refresh" "docs Session.refresh" "docs build_index" "docs D-002" \
		"def long_sig" "module src" "module ." "file src/auth/session.py" "file tools/big.py" "unresolved" "search Session.refresh" "trace task-030" "trace 007"; do
		# shellcheck disable=SC2086
		out=$(cd "$R" && nav $qa)
		contract "$mode 29 contract: $qa" "$out"
	done

	# 35. outline, show, tree, and file on a doc (Task 025).
	out=$(cd "$R" && nav outline probe-c)
	has "$mode 35a outline: budget line second" "$(printf '%s\n' "$out" | sed -n 2p)" '^budget    docs/probes/probe-c.md is'
	has "$mode 35b outline: frontmatter" "$out" '^fm        id: probe-c · status: open'
	has "$mode 35c outline: headings with lines" "$out" '^L14 *## Findings  (16 lines'
	has "$mode 35d outline: a heading under a heading" "$out" '### Q2 Open question'
	hasnt "$mode 35e outline: a fenced line is no heading" "$out" 'not a heading'
	has "$mode 35f outline: item ids, each with its line" "$out" '^items     4: F3 L16 ~[0-9]* · F30 L18 ~[0-9]* · D1 L20 ~[0-9]* · Q2 L26'
	out=$(cd "$R" && nav show probe-c F3)
	has "$mode 35g show: an item, with its range" "$out" '^show      docs/probes/probe-c.md  F3  L16-17'
	has "$mode 35h show: the item runs to the next one" "$out" 'continues here'
	hasnt "$mode 35i show: F3 never matches F30" "$out" 'Thirtieth'
	has "$mode 35j show: budget line second" "$(printf '%s\n' "$out" | sed -n 2p)" '^budget    shown'
	out=$(cd "$R" && nav show probe-c findings Deliberation)
	has "$mode 35k show: a heading, any case" "$out" '^show      docs/probes/probe-c.md  Findings  L14-29'
	has "$mode 35l show: the section holds its subsections" "$out" 'Body of Q2.'
	has "$mode 35m show: several at once" "$out" '^show      docs/probes/probe-c.md  Deliberation  L30-32'
	has "$mode 35n show: original lines, fences kept" "$out" '^# not a heading$'
	out=$(cd "$R" && nav show probe-c Nothing)
	has "$mode 35o show: a miss says what to do" "$out" 'not found: sp outline'
	out=$(cd "$R" && nav show adr-0099 Decision 2>&1)
	has "$mode 35E an unknown id names the highest of its kind" "$out" '^sp: adr-0099 names no doc: the highest adr here is adr-0030$'
	hasnt "$mode 35F an unknown id is not sent to sp check" "$out" 'sp check'
	out=$(cd "$R" && nav show product-epic-099 Goal 2>&1)
	has "$mode 35G an unknown id of an absent kind says so" "$out" 'names no doc: there is no product-epic here'
	out=$(cd "$R" && nav show docs/adr/0099-none.md Decision 2>&1)
	has "$mode 35H an unknown path says so" "$out" 'names no doc: no doc at that path'
	# A doc outside the kind directories (a nested fixture) is no artifact here:
	# its id: never wins over the workspace's own adr, which has a path id.
	mkfile "$R/vendor/kit/docs/adr/0001-kit.md" <<'EOF'
---
id: adr-0001
title: "Kit"
relates: []
---
EOF
	out=$(cd "$R" && nav outline adr-0001 2>&1)
	has "$mode 35I an id names an artifact, not a nested doc" "$out" 'docs/adr/0001-old.md'
	hasnt "$mode 35J a nested doc's id is passed over" "$out" 'vendor/kit'
	p=$(cd "$R" && nav new probe "Nested" --relates adr-0001 | awk '$1 == "new" { print $3 }')
	out=$(cat "$R/$p" 2>&1)
	has "$mode 35K a write verb links the artifact" "$out" '^  - adr-0001$'
	hasnt "$mode 35L a write verb never links the nested doc" "$out" 'vendor/kit'
	rm -rf "$R/vendor" "$R/$p"
	out=$(cd "$R" && nav show probe-c Trigger | head -n 1)
	if [ "$mode" = nomdq ]; then has "$mode 35p show without mdq says reduced" "$out" 'reduced: no mdq'
	else has "$mode 35p show names mdq" "$out" '· awk · mdq'; fi
	out=$(cd "$R" && nav tree direction-030)
	has "$mode 35q tree: summary first" "$(printf '%s\n' "$out" | sed -n 2p)" '^tree      direction-030  docs/directions/030-d.md  · [0-9]* descendants'
	has "$mode 35r tree: next free numbers" "$out" '^next      direction-032 · epic-032 · task-045 · plan-031 · adr-0031 · story-002'
	has "$mode 35s tree: a child" "$out" '^  epic-030  E30'
	has "$mode 35t tree: a grandchild" "$out" '^    task-030  T30'
	has "$mode 35u tree: an open probe, with its state" "$out" '^      probe-c  Probe C  \[open\]'
	has "$mode 35v tree: a Plan under its Task" "$out" '^      plan-030  P30'
	has "$mode 35w tree: a Task by its Plans" "$out" 'task-031  T31  \[0/1 plans implemented\]'
	hasnt "$mode 35x tree: a downward relates is no child" "$(cd "$R" && nav tree task-040)" 'epic-031'
	out=$(cd "$R" && nav tree docs/directions/002-b.md)
	has "$mode 35y tree: a superseded root says so" "$out" '^tree      .*superseded by direction-030'
	hasnt "$mode 35z tree: its successor is no child" "$out" '^  direction-030'
	out=$(cd "$R" && nav file docs/tasks/030-t.md)
	has "$mode 35A file on a doc: its trace" "$out" '^trace     task-030: T thirty.'
	has "$mode 35B file on a doc: its tree" "$out" '^tree      task-030'
	hasnt "$mode 35C file on a doc: no empty on-match" "$out" 'on-match  none'
	for qa in "outline probe-c" "show probe-c Findings" "tree direction-030" "file docs/tasks/030-t.md"; do
		# shellcheck disable=SC2086
		contract "$mode 35 contract: $qa" "$(cd "$R" && nav $qa)"
	done

	# 30. check: what breaks navigation, and drift (Task 023).
	out=$(cd "$R" && nav check task-040)
	has "$mode 30a a clean doc reports nothing" "$out" '^ok        nothing to report'
	has "$mode 30b one-doc summary" "$out" '^check     docs/tasks/040-clean.md: 0 breaking · 0 drift'
	out=$(cd "$R" && nav check --all)
	has "$mode 30c workspace summary first" "$(printf '%s\n' "$out" | sed -n 2p)" '^check     [0-9]* artifacts · [0-9]* breaking in'
	has "$mode 30d no frontmatter" "$out" '^break     docs/tasks/005-classes.md  frontmatter  none'
	has "$mode 30e does not parse" "$out" '^break     docs/tasks/041-bad.md  frontmatter  .*does not parse'
	has "$mode 30f no closing fence" "$out" '^break     docs/tasks/042-open.md  frontmatter  no closing ---'
	has "$mode 30g missing title" "$out" '^break     docs/plans/001-p.md  title  missing'
	has "$mode 30h path id is not kind-prefixed" "$out" '^break     docs/tasks/001-t.md  id  is the path: want task-001'
	has "$mode 30i a shared id" "$out" '^break     docs/plans/007-p.md  id  007 is shared by 3 docs'
	has "$mode 30j a mapping link item" "$out" '^break     docs/adr/0030-map.md  supersedes  item 1 is a mapping'
	has "$mode 30k a note after a link" "$out" '^break     docs/adr/0011-after.md  supersedes  item 1 carries a note'
	has "$mode 30l a broken link" "$out" '^break     docs/tasks/002-noint.md  relates  docs/missing/404.md resolves to no doc'
	hasnt "$mode 30m a Direction's bare id: not-downward settles it (adr-0007)" "$out" '^break     docs/directions/031-d.md  relates  007'
	has "$mode 30n supersedes without superseded-by" "$out" '^break     docs/adr/0020-k.md  superseded-by  missing docs/adr/0021-k2.md'
	has "$mode 30o superseded-by without supersedes" "$out" '^break     docs/adr/0023-own2.md  supersedes  missing docs/adr/0022-own.md'
	has "$mode 30p a legacy status with no edge" "$out" '^break     docs/adr/0024-legacy.md  superseded-by  status says superseded'
	has "$mode 30q status on a Task is drift" "$out" '^drift     docs/tasks/043-status.md  status  written on a task'
	has "$mode 30r relates pointing down is drift" "$out" '^drift     docs/epics/031-down.md  relates  task-040 points down'
	hasnt "$mode 30s relates pointing up is not" "$out" 'docs/epics/031-down.md  relates  direction-030'
	has "$mode 30t missing intent is drift" "$out" '^drift     docs/tasks/002-noint.md  intent  missing'
	has "$mode 30u another workspace is drift, by path" "$out" '^drift     docs/tasks/044-cross.md  relates  other/docs/tasks/001-x.md names another workspace'
	has "$mode 30v a repo:id this machine cannot resolve is drift" "$out" '^drift     docs/tasks/044-cross.md  relates  orchestrator:probe-x not verified: no workspace orchestrator'
	has "$mode 30w a handbook entry without a Stage" "$out" '^drift     docs/handbook/gotchas.md  entry  "No stage here" has no Stage'
	hasnt "$mode 30x a full handbook entry is not drift" "$out" '"Refresh races"'
	hasnt "$mode 30y ledgers are not artifacts" "$out" 'LEDGER.md'
	hasnt "$mode 30z research is not an artifact" "$out" 'docs/knowledge/notes.md'
	out=$(cd "$R" && nav check | head -n 1)
	if [ "$mode" = noyq ]; then hasnt "$mode 30A header without yq" "$out" '· yq'; else has "$mode 30A header names yq" "$out" '· awk · yq'; fi
	out=$(cd "$R" && nav check)
	has "$mode 30B the default answer is capped" "$out" '^more      +[0-9]* more lines'
	contract "$mode 30C contract: check" "$out"
	out=$(cd "$R" && nav check nothing-999 2>&1)
	has "$mode 30D an unknown doc says what to do" "$out" 'names no doc: name it by kind-prefixed id'
	out=$(cd "$R" && nav docs Session.refresh)
	has "$mode 30E a read answer counts malformed docs" "$out" '^check     [0-9]* docs in this answer are malformed: run sp check'
	out=$(cd "$R" && nav trace task-040)
	hasnt "$mode 30F a clean trace has no check line" "$out" '^check'
	out=$(cd "$R" && nav trace task-030)
	has "$mode 30G a trace counts malformed docs" "$out" '^check     [0-9]* docs in this trace are malformed'

	# State stays out of the work tree.
	st=$(git -C "$R" status --porcelain --ignored | grep -v -e ' docs/directions/002-b.md$' || :)
	[ -z "$st" ] && ok "$mode 12 nav adds nothing to the work tree" || no "$mode 12 nav adds nothing to the work tree" "$st"
	[ -f "$R/.git/nav/tags" ] && ok "$mode 13 tags under git-common-dir" || no "$mode 13 tags under git-common-dir"

	# 31. Write verbs (Task 024). They run last: they change the work tree.
	export SP_TODAY=2026-10-09
	out=$(cd "$R" && nav new task "A New Task: with *punctuation*" --relates epic-030 --intent "New task intent.")
	has "$mode 31a new allocates the next number" "$out" '^new       task-045  docs/tasks/045-a-new-task-with-punctuation.md'
	has "$mode 31b what it wrote passes check" "$out" '^check     docs/tasks/045-a-new-task-with-punctuation.md: 0 breaking · 0 drift'
	f=$R/docs/tasks/045-a-new-task-with-punctuation.md
	has "$mode 31c id, title, created, intent, relates" "$(sed -n 1,9p "$f")" '^relates:$'
	has "$mode 31d title quoted" "$(cat "$f")" '^title: "A New Task: with \*punctuation\*"$'
	has "$mode 31e the relates link is kind-prefixed" "$(cat "$f")" '^  - epic-030$'
	has "$mode 31f skeleton heading" "$(cat "$f")" '^# Task 045: A New Task'
	has "$mode 31g skeleton sections" "$(cat "$f")" '^## Notes$'
	has "$mode 31g2 a task skeleton carries the effect check (adr-0013)" "$(cat "$f")" '^## Effect check$'
	out=$(cd "$R" && nav new adr "Next ADR")
	has "$mode 31h ADR numbers have four digits" "$out" '^new       adr-0031  docs/adr/0031-next-adr.md'
	out=$(cd "$R" && nav new probe "Why it broke")
	has "$mode 31i a probe gets a dated id" "$out" '^new       probe-2026-10-09-why-it-broke  docs/probes/probe-2026-10-09-why-it-broke.md'
	has "$mode 31j a probe opens" "$(cat "$R/docs/probes/probe-2026-10-09-why-it-broke.md")" '^status: open$'
	out=$(cd "$R" && nav new probe "Why it broke" 2>&1)
	has "$mode 31j2 a probe id that exists is refused" "$out" 'exists: pick another title'
	out=$(cd "$R" && nav new probe "Why it broke again" 2>&1)
	has "$mode 31j3 the refusal leaves no lock behind" "$out" '^new       probe-2026-10-09-why-it-broke-again '
	out=$(cd "$R" && nav new story "A story" --relates "docs/PRODUCT.md#D-002")
	has "$mode 31k product kinds, and a PRODUCT.md anchor" "$out" '^new       story-002  docs/product/stories/002-a-story.md'
	has "$mode 31l the anchor is kept" "$(cat "$R/docs/product/stories/002-a-story.md")" '^  - docs/PRODUCT.md#D-002$'
	(cd "$R" && "$SP" new task "Parallel one" >/dev/null 2>&1) &
	(cd "$R" && "$SP" new task "Parallel two" >/dev/null 2>&1) &
	wait
	n1=$(ls "$R/docs/tasks" | grep -c 'parallel-one'); n2=$(ls "$R/docs/tasks" | grep -c 'parallel-two')
	nums=$(ls "$R/docs/tasks" | grep parallel | cut -c1-3 | sort -u | wc -l | tr -d ' ')
	[ "$n1$n2$nums" = 112 ] && ok "$mode 31m two parallel news never share a number" || no "$mode 31m two parallel news never share a number" "$(ls "$R/docs/tasks")"
	before=$(find "$R/docs" -type f | wc -l)
	out=$(cd "$R" && nav new task "Broken link" --relates nothing-999)
	has "$mode 31n a broken relates refuses" "$out" 'names no doc'
	out=$(cd "$R" && nav new epic "Down link" --relates task-040)
	has "$mode 31o a downward relates refuses and says why" "$out" 'relates points up'
	out=$(cd "$R" && nav new adr "Shared" --relates 007)
	has "$mode 31p an ambiguous relates refuses" "$out" 'is ambiguous'
	[ "$(find "$R/docs" -type f | wc -l)" = "$before" ] && ok "$mode 31q a refusal writes nothing" || no "$mode 31q a refusal writes nothing"
	out=$(cd "$R" && nav new widget "x")
	has "$mode 31r an unknown kind lists the kinds" "$out" 'one of direction epic task'
	# An intent holding ": ", "#" or a quote is written quoted, so the frontmatter parses.
	out=$(cd "$R" && nav new task "Colon intent" --intent 'Every state written as status: has a "line" # here.')
	has "$mode 31s a colon in the intent still passes check" "$out" ': 0 breaking · 0 drift'
	f=$(printf '%s\n' "$out" | awk '$1 == "new" { print $3 }')
	has "$mode 31t the intent is quoted and escaped" "$(cat "$R/$f")" '^intent: "Every state written as status: has a \\"line\\" # here\."$'
	id=$(printf '%s\n' "$out" | awk '$1 == "new" { print $2 }')
	has "$mode 31u trace reads it back whole" "$(cd "$R" && nav trace "$id")" 'Every state written as status: has a'
	rm -f "$R/$f"

	# supersede: both edges, nothing else on the predecessor, idempotent.
	body=$(sed '1,/^---$/d' "$R/docs/adr/0023-own2.md" | sed '1,/^---$/d')
	out=$(cd "$R" && nav supersede adr-0031 --of adr-0025)
	has "$mode 32a the successor gains supersedes" "$out" '^supersede adr-0031  supersedes += adr-0025 (changed)'
	has "$mode 32b the predecessor gains superseded-by" "$out" '^supersede adr-0025  superseded-by += adr-0031 (changed)'
	d=$(cd "$R" && git diff -U0 docs/adr/0025-legacy2.md | grep '^[-+][^-+]')
	[ "$d" = "$(printf '+superseded-by:\n+  - adr-0031')" ] && ok "$mode 32c the predecessor changes by that key only" || no "$mode 32c the predecessor changes by that key only" "$d"
	cp "$R/docs/adr/0025-legacy2.md" "$TMP/p1"; cp "$R/docs/adr/0031-next-adr.md" "$TMP/s1"
	out=$(cd "$R" && nav supersede adr-0031 --of adr-0025)
	has "$mode 32d a second run is unchanged" "$out" 'superseded-by += adr-0031 (unchanged)'
	cmp -s "$TMP/p1" "$R/docs/adr/0025-legacy2.md" && cmp -s "$TMP/s1" "$R/docs/adr/0031-next-adr.md" && ok "$mode 32e idempotent, byte for byte" || no "$mode 32e idempotent, byte for byte"
	out=$(cd "$R" && nav supersede adr-0021 --of adr-0020)
	has "$mode 32f an inline list that has it is unchanged" "$out" 'supersedes += adr-0020 (unchanged)'
	has "$mode 32g the missing backward edge is written" "$out" 'superseded-by += adr-0021 (changed)'
	out=$(cd "$R" && nav check adr-0020)
	hasnt "$mode 32h check no longer reports the disagreement" "$out" 'missing docs/adr/0021-k2.md'
	out=$(cd "$R" && nav docs kp_fn)
	hasnt "$mode 32i the predecessor stays sealed" "$out" 'on-match  docs/adr/0020-k.md'
	out=$(cd "$R" && nav supersede adr-0021 --of adr-0021)
	has "$mode 32j a doc does not supersede itself" "$out" 'does not supersede itself'

	# relate: one upward edge, refused otherwise.
	out=$(cd "$R" && nav relate task-040 --to direction-030)
	has "$mode 33a relate adds an upward edge" "$out" '^relate    task-040  relates += direction-030 (changed)'
	has "$mode 33b inline list grows in place" "$(cat "$R/docs/tasks/040-clean.md")" '^relates: \[epic-030, direction-030\]$'
	out=$(cd "$R" && nav relate task-040 --to direction-030)
	has "$mode 33c relate is idempotent" "$out" '(unchanged)'
	out=$(cd "$R" && nav relate task-040 --to plan-030)
	has "$mode 33d a downward edge refuses" "$out" 'relates points up'
	out=$(cd "$R" && nav relate task-040 --to nothing-1)
	has "$mode 33e a broken edge refuses" "$out" 'names no doc'

	# A link into another workspace (repo:id, or a path from the shared folder)
	# is written as given once its target is found there, as check reads it.
	S=$TMP/side
	rm -rf "$S"
	mkdir -p "$S/docs/epics"
	git -C "$S" init -q
	printf -- '---\nid: epic-001\ntitle: "S"\ncreated: 2026-10-13\nrelates: []\n---\n\n# Epic 001: S\n' >"$S/docs/epics/001-s.md"
	out=$(cd "$R" && nav new task "Cross id" --relates side:epic-001)
	has "$mode 33f new takes repo:id" "$out" '^new       task-'
	f=$(printf '%s\n' "$out" | awk '$1 == "new" { print $3 }')
	has "$mode 33g written as given" "$(cat "$R/$f")" '^  - side:epic-001$'
	has "$mode 33h and check reads it as another workspace" "$(cd "$R" && nav check "$f")" '0 breaking'
	rm -f "$R/$f"
	out=$(cd "$R" && nav new task "Cross path" --relates ../side/docs/epics/001-s.md)
	f=$(printf '%s\n' "$out" | awk '$1 == "new" { print $3 }')
	has "$mode 33i new takes a path, ../ dropped" "$(cat "$R/$f" 2>&1)" '^  - side/docs/epics/001-s.md$'
	rm -f "$R/$f"
	out=$(cd "$R" && nav new task "Cross miss" --relates side:epic-009)
	has "$mode 33j a missing id there refuses, saying where" "$out" 'side:epic-009 names no doc: in side, epic-009 names no doc'
	out=$(cd "$R" && nav new task "Cross nowhere" --relates nowhere:epic-001)
	has "$mode 33k a missing workspace refuses" "$out" 'no workspace nowhere with a docs/'
	out=$(cd "$R" && nav new task "Cross abs" --relates "$S/docs/epics/001-s.md")
	has "$mode 33l an absolute path refuses with the form to use" "$out" 'is an absolute path: name a doc in another workspace'
	hasnt "$mode 33m nothing was written on a refusal" "$(ls "$R/docs/tasks")" 'cross-[man]'
	cp "$R/docs/tasks/040-clean.md" "$TMP/t0"
	out=$(cd "$R" && nav relate task-040 --to side:epic-001)
	has "$mode 33n relate takes repo:id" "$out" 'relates += side:epic-001 (changed)'
	cp "$TMP/t0" "$R/docs/tasks/040-clean.md"
	out=$(cd "$R" && nav show side:epic-001 Goal)
	has "$mode 33o a read of repo:id answers there (task-041)" "$out" "^sp show epic-001 · $S "

	# ledger: the line in ADR 0004 format; status only on a probe close.
	cp "$R/docs/tasks/040-clean.md" "$TMP/t1"
	out=$(cd "$R" && nav ledger done task-040 "seen in use at the fixture")
	out=$(cd "$R" && nav ledger implemented plan-030 "1/1 passed" && nav tree task-031)
	has "$mode 35D tree: state from the ledger" "$out" '^tree      task-031  docs/tasks/031-x.md  · 1 descendants  \[implemented (1/1 plans)\]'
	# A Plan that serves two Tasks counts for both (ADR 0004: every Plan relating to it).
	for n in 090 091; do printf -- '---\nid: task-%s\ntitle: "T%s"\nrelates: [epic-030]\n---\n' $n $n | mkfile "$R/docs/tasks/$n-shared.md"; done
	printf -- '---\nid: plan-090\ntitle: "P90"\nrelates: [task-090, task-091]\n---\n' | mkfile "$R/docs/plans/090-shared.md"
	out=$(cd "$R" && nav ledger implemented plan-090 "1/1 passed" && nav tree epic-030)
	has "$mode 35G tree: a shared Plan counts for its first Task" "$out" 'task-090  T090  \[implemented (1/1 plans)\]'
	has "$mode 35H tree: a shared Plan counts for its last Task" "$out" 'task-091  T091  \[implemented (1/1 plans)\]'
	# A cut tree says what tree takes: a branch or --all, not --type, which it ignores.
	i=100; while [ $i -lt 170 ]; do printf -- '---\nid: plan-%s\ntitle: "P%s"\nrelates: [task-090]\n---\n' $i $i | mkfile "$R/docs/plans/$i-many.md"; i=$((i + 1)); done
	out=$(cd "$R" && nav tree task-090)
	has "$mode 35I a cut tree names a branch and --all" "$out" '^more      +[0-9]* more lines (sp tree <descendant id> reads one branch; --all prints them all)$'
	hasnt "$mode 35J a cut tree never offers --type" "$out" '\-\-type'
	rm "$R"/docs/plans/1[0-6][0-9]-many.md
	rm "$R/docs/tasks/090-shared.md" "$R/docs/tasks/091-shared.md" "$R/docs/plans/090-shared.md"
	# A symlink names a file already indexed: its definitions are not listed twice.
	ln -s util.sh "$R/src/util-link.sh"
	out=$(cd "$R" && nav def build_index)
	[ "$(printf '%s\n' "$out" | grep -c '^def ')" = 1 ] && ok "$mode 35K a symlink adds no second definition" || no "$mode 35K a symlink adds no second definition" "$out"
	rm "$R/src/util-link.sh"
	has "$mode 34a a done line" "$(cat "$R/docs/tasks/LEDGER.md")" '^- task-040 — done 2026-10-09 — effect: seen in use at the fixture$'
	cmp -s "$TMP/t1" "$R/docs/tasks/040-clean.md" && ok "$mode 34b the Task itself is untouched" || no "$mode 34b the Task itself is untouched"
	out=$(cd "$R" && nav ledger not-achieved task-040 "nobody used it")
	has "$mode 34c an effect-not-achieved line" "$(cat "$R/docs/tasks/LEDGER.md")" '^- task-040 — effect not achieved 2026-10-09 — nobody used it$'
	out=$(cd "$R" && nav ledger implemented plan-030 "3/3 passed")
	has "$mode 34d an implemented line" "$(cat "$R/docs/plans/LEDGER.md")" '^- plan-030 — implemented 2026-10-09 — verification: 3/3 passed$'
	out=$(cd "$R" && nav ledger done plan-030 "x")
	has "$mode 34e the wrong kind refuses" "$out" 'done takes a direction, epic, task or story, and plan-030 is a plan'
	out=$(cd "$R" && nav ledger reconcile probe-b "found and fixed")
	has "$mode 34f a reconcile line" "$(cat "$R/docs/probes/LEDGER.md")" '^- probe-b — reconciled 2026-10-09 — found and fixed$'
	has "$mode 34g and the probe's status" "$(cat "$R/docs/probes/probe-b.md")" '^status: reconciled$'
	out=$(cd "$R" && nav docs Session.refresh)
	hasnt "$mode 34h the reconciled probe is sealed" "$out" 'on-match  docs/probes/probe-b.md'
	out=$(cd "$R" && nav ledger reconcile probe-p "resolved it")
	has "$mode 34i a product probe resolves" "$(cat "$R/docs/product/probes/LEDGER.md")" '^probe-p — resolved 2026-10-09 — outcome: resolved it$'
	has "$mode 34j its status" "$(cat "$R/docs/product/probes/probe-p.md")" '^status: resolved$'
	out=$(cd "$R" && "$NAV" ledger done task-040 "x" 2>&1)
	has "$mode 34k nav refuses write verbs" "$out" 'run sp ledger'
	contract "$mode 34l contract: new" "$(cd "$R" && nav new task "Contract")"
	migrate_tests
	frontier_tests
	export_tests
	request_tests
	block_tests
	check_tests
	help_tests
	unset SP_TODAY
}

if "$SP" --help >/dev/null 2>&1 && SP_CTAGS= sh -c 'for d in $(echo "$PATH" | tr : " ") /opt/homebrew/bin /usr/local/bin; do "$d/ctags" --version 2>/dev/null | grep -q "Universal Ctags" && exit 0; done; exit 1'; then
	run_mode ctags ""
	run_mode noyq "" none
	run_mode nomdq "" "" none
else
	echo "== mode: ctags skipped (Universal Ctags not found)"
fi
run_mode grep none
log_tests

# 45. Workspace names (task-040, adr-0015 §1-3): a <name>: link resolves to one
# checkout, by declared name, from any worktree; duplicates are refused. Run once.
ws_tests() {
	echo "== workspace names"
	W=$TMP/ws
	rm -rf "$W"; mkdir -p "$W"
	mkws() { # mkws <dir> [declared name]: a committed repo with one Epic
		mkdir -p "$1/docs/epics"
		git -C "$1" init -q
		printf -- '---\nid: epic-001\ntitle: "E"\ncreated: 2026-10-13\nrelates: []\n---\n\n# Epic 001: E\n' >"$1/docs/epics/001-e.md"
		[ -z "${2:-}" ] || printf '%s\n' "$2" >"$1/docs/.workspace"
		git -C "$1" add -A && git -C "$1" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm init
	}
	mkws "$W/home"; mkws "$W/side"; mkws "$W/clone-folder" named
	mkws "$W/twin"; mkws "$W/twin-copy" twin
	mkdir -p "$W/.worktrees"
	git -C "$W/home" worktree add -q "$W/.worktrees/home-b" -b b 2>/dev/null
	git -C "$W/side" worktree add -q "$W/side-waiting" -b w 2>/dev/null
	newt() { # newt <workspace> <link>: the new line, then the file is removed
		o=$(cd "$1" && "$SP" new task "Cross" --relates "$2" 2>&1)
		f=$(printf '%s\n' "$o" | awk '$1 == "new" { print $3 }')
		[ -z "$f" ] || rm -f "$1/$f"
		printf '%s\n' "$o"
	}
	has "45a main checkout: a sibling by folder name" "$(newt "$W/home" side:epic-001)" '^new       task-'
	has "45b worktree under .worktrees: the same link resolves" "$(newt "$W/.worktrees/home-b" side:epic-001)" '^new       task-'
	has "45c a declared docs/.workspace name wins over the folder" "$(newt "$W/home" named:epic-001)" '^new       task-'
	out=$(newt "$W/home" clone-folder:epic-001)
	has "45d a declared repo is not found by its folder name" "$out" 'no workspace clone-folder with a docs/ in '"$W"', and no entry for it in /nonexistent/sp-workspaces'
	hasnt "45e a worktree beside its main collapses to it" "$(newt "$W/home" side:epic-001)" 'two checkouts'
	has "45e2 a worktree is named by its main worktree" "$(newt "$W/side-waiting" home:epic-001)" '^new       task-'
	out=$(newt "$W/home" twin:epic-001)
	has "45f two clones claiming one name refuse" "$out" 'two checkouts claim the name twin'
	has "45g the refusal names both paths" "$out" "$W/twin-copy and $W/twin:\\|$W/twin and $W/twin-copy:"
	has "45g2 and the map to pin one in" "$out" 'pin one in /nonexistent/sp-workspaces as "twin <path>"'
	hasnt "45h nothing was written on a refusal" "$(ls "$W/home/docs/tasks" 2>/dev/null)" 'cross'
	printf '# pins\ntwin  %s\n' "$W/twin-copy" >"$TMP/wsmap"
	has "45i a map entry pins one and wins over the scan" "$(SP_WORKSPACES=$TMP/wsmap newt "$W/home" twin:epic-001)" '^new       task-'
	printf 'side %s\n' "$W/side-waiting" >"$TMP/wsmap"
	has "45j a map entry naming a worktree collapses to its main" "$(SP_WORKSPACES=$TMP/wsmap newt "$W/.worktrees/home-b" side:epic-001)" '^new       task-'
	printf 'side %s\n' "$W/nowhere" >"$TMP/wsmap"
	has "45k a map entry to no checkout refuses, naming the map" "$(SP_WORKSPACES=$TMP/wsmap newt "$W/home" side:epic-001)" "the map $TMP/wsmap pins side to $W/nowhere"
	git -C "$W/.worktrees/home-b" checkout -q -b t2 2>/dev/null
	mkdir -p "$W/.worktrees/home-b/docs/tasks"
	printf -- '---\nid: task-001\ntitle: "T"\ncreated: 2026-10-13\nrelates: []\n---\n\n# Task 001: T\n' >"$W/.worktrees/home-b/docs/tasks/001-t.md"
	out=$(cd "$W/.worktrees/home-b" && "$SP" relate task-001 --to side:epic-001 2>&1)
	has "45l relate --to resolves from a worktree" "$out" 'relates += side:epic-001 (changed)'
	has "45m the link is written as given" "$(cat "$W/.worktrees/home-b/docs/tasks/001-t.md")" '^relates: \[side:epic-001\]$'
}
ws_tests

# Read verbs follow a <name>:<id> link into the workspace it names, read-only
# (task-041, adr-0015 §4): two fixture workspaces, hub and sib, linked by name.
xws_tests() {
	echo "== reads across workspaces"
	X=$TMP/xws
	rm -rf "$X"; mkdir -p "$X/hub" "$X/sib"
	git -C "$X/hub" init -q; git -C "$X/sib" init -q
	xd() { mkfile "$1"; }
	printf -- '---\nid: direction-001\ntitle: "D"\ncreated: 2026-12-03\nintent: D one.\nrelates: []\n---\n\n# Direction 001: D\n' | xd "$X/hub/docs/directions/001-d.md"
	printf -- '---\nid: epic-001\ntitle: "E"\ncreated: 2026-12-03\nintent: E one.\nrelates: [direction-001]\n---\n\n# Epic 001: E\n\n## Tasks\n\nsib:task-009 is cited elsewhere but was never written.\n\n| Task | Repo | Depends on |\n|---|---|---|\n| sib:task-001 | sib | — |\n| sib:task-002 | sib | sib:task-001 |\n\n## Sequencing\n' | xd "$X/hub/docs/epics/001-e.md"
	printf -- '---\nid: epic-002\ntitle: "E2"\ncreated: 2026-12-03\nintent: E two.\nrelates: [direction-001]\n---\n\n# Epic 002: E2\n\n## Tasks\n\n| Task | Repo | Depends on |\n|---|---|---|\n| nowhere:task-001 | nowhere | — |\n' | xd "$X/hub/docs/epics/002-e.md"
	printf -- '---\nid: task-005\ntitle: "H5"\ncreated: 2026-12-03\nintent: H five.\nrelates: [direction-001]\n---\n' | xd "$X/hub/docs/tasks/005-h.md"
	printf -- '---\nid: task-001\ntitle: "T1"\ncreated: 2026-12-03\nintent: T one.\nrelates: [hub:epic-001]\n---\n' | xd "$X/sib/docs/tasks/001-a.md"
	printf -- '---\nid: task-002\ntitle: "T2"\ncreated: 2026-12-03\nintent: T two.\nrelates: [hub:epic-001]\n---\n' | xd "$X/sib/docs/tasks/002-b.md"
	printf -- '---\nid: task-003\ntitle: "T3"\ncreated: 2026-12-03\nintent: T three.\nrelates: [hub:task-005, hub:epic-001]\n---\n' | xd "$X/sib/docs/tasks/003-c.md"
	printf -- '---\nid: task-004\ntitle: "T4"\ncreated: 2026-12-03\nintent: T four.\nrelates: [hub:epic-009]\n---\n' | xd "$X/sib/docs/tasks/004-d.md"
	printf -- '---\nid: task-006\ntitle: "T6"\ncreated: 2026-12-03\nintent: T six.\nrelates: [nowhere:epic-001]\n---\n' | xd "$X/sib/docs/tasks/006-f.md"
	printf '%s\n' "- task-001 — done 2026-12-01 — effect: seen in use" "- task-002 — implemented 2026-12-01 — evidence: built" | xd "$X/sib/docs/tasks/LEDGER.md"
	cp -R "$X/hub/docs" "$TMP/hubdocs0"; cp -R "$X/sib/docs" "$TMP/sibdocs0"

	# trace goes on in the workspace the link names, ids shown with its name.
	out=$(cd "$X/sib" && "$SP" trace task-001)
	has "46a trace follows a name link" "$out" '^trace     hub:epic-001: E one.$'
	has "46b and goes on up there" "$out" '^trace     hub:direction-001: D one.$'
	hasnt "46c no longer says not followed" "$out" 'not followed'
	has "46d a same-tier entry there is passed over" "$(cd "$X/sib" && "$SP" trace task-003)" '^trace     hub:epic-001: E one.$'
	has "46e a missing id there is a broken link, saying where" "$(cd "$X/sib" && "$SP" trace task-004)" '^trace     broken link: hub:epic-009 (in hub, epic-009 names no doc'
	has "46f a name found nowhere is said, not followed" "$(cd "$X/sib" && "$SP" trace task-006)" '^trace     another workspace: nowhere:epic-001 (not followed: no workspace nowhere'
	has "46g a link already followed is a cycle" "$(cd "$X/sib" && SP_XSEEN=hub:epic-001 "$SP" trace task-001)" '^trace     cycle at hub:epic-001$'

	# check verifies the target there.
	out=$(cd "$X/sib" && "$SP" check task-001)
	has "46h check: a target found there is nothing to report" "$out" '0 breaking · 0 drift'
	has "46i check: a target missing there breaks" "$(cd "$X/sib" && "$SP" check task-004)" '^break     docs/tasks/004-d.md  relates  hub:epic-009 names no doc: in hub, epic-009 names no doc'
	has "46j check: a name found nowhere is drift" "$(cd "$X/sib" && "$SP" check task-006)" '^drift     docs/tasks/006-f.md  relates  nowhere:epic-001 not verified: no workspace nowhere'
	out=$(cd "$X/sib" && "$SP" check)
	has "46k check of the workspace counts both" "$out" '1 breaking in 1 docs · 1 drift in 1 docs'

	# frontier reads each manifest Task in its owning ledger.
	out=$(cd "$X/hub" && "$SP" frontier)
	has "46l frontier: the open count" "$out" '^epic      epic-001  Tasks in sib (1/2 open) → sp -C <repo> frontier; sp ledger done here once seen · E one.$'
	has "46m frontier: no Task read keeps the class as before" "$out" '^epic      epic-002  Tasks in nowhere → sp -C <repo> frontier; sp ledger done here once seen · E two.$'
	printf '%s\n' "- task-002 — done 2026-12-02 — effect: seen in use" >>"$X/sib/docs/tasks/LEDGER.md"
	out=$(cd "$X/hub" && "$SP" frontier)
	has "46n frontier: all closed there says so" "$out" '^epic      epic-001  Tasks closed in sib (2/2) → sp ledger done here once the Epic effect is seen · E one.$'
	has "46o frontier: prose in the Tasks section is no row" "$(cd "$X/hub" && "$SP" tree epic-001)" ' · 2 descendants'
	has "46p export keeps one workspace (adr-0010)" "$(cd "$X/hub" && "$SP" export epic-001)" '"class":"Tasks in sib"'

	# tree shows the Tasks there, and a parent there.
	out=$(cd "$X/hub" && "$SP" tree epic-001)
	has "46q tree: a manifest Task with its state there" "$out" '^  sib:task-001  T1  \[done 2026-12-01\]$'
	has "46r tree: each manifest Task" "$out" '^  sib:task-002  T2  \[done 2026-12-02\]$'
	has "46s tree: an unread one says why" "$(cd "$X/hub" && "$SP" tree epic-002)" '^  nowhere:task-001  not read: no workspace nowhere'
	has "46t tree: a parent in another workspace" "$(cd "$X/sib" && "$SP" tree task-001)" '^parent    hub:epic-001  E$'

	# show, outline and the other reads take <name>:<id> and answer there.
	has "46u show <name>:<id> answers there" "$(cd "$X/sib" && "$SP" show hub:epic-001 Tasks)" '^| sib:task-001 | sib | — |$'
	has "46v outline <name>:<id> answers there" "$(cd "$X/sib" && "$SP" outline hub:epic-001)" "^sp outline epic-001 · $X/hub "
	has "46w trace <name>:<id> starts there" "$(cd "$X/sib" && "$SP" trace hub:epic-001)" '^trace     epic-001: E one.$'
	has "46x a name found nowhere refuses" "$(cd "$X/sib" && "$SP" show nowhere:epic-001 Goal 2>&1)" 'nowhere:epic-001 names no doc: no workspace nowhere'

	# Reads write nothing in either workspace.
	printf '%s\n' "- task-002 — done 2026-12-02 — effect: seen in use" >>"$TMP/sibdocs0/tasks/LEDGER.md"
	has "46y nothing written in hub" "$(diff -r "$TMP/hubdocs0" "$X/hub/docs" && echo same)" '^same$'
	has "46z nothing written in sib" "$(diff -r "$TMP/sibdocs0" "$X/sib/docs" && echo same)" '^same$'
}
xws_tests

# 47. A hub frontier lists its Epics' open sibling Tasks (task-042, adr-0015
# amendment 2026-12-03): a hub and two sibling workspaces, s1 and s2.
hub_tests() {
	echo "== hub frontier"
	H=$TMP/hub
	rm -rf "$H"; mkdir -p "$H/hub" "$H/s1" "$H/s2"
	for w in hub s1 s2; do git -C "$H/$w" init -q; done
	hd() { mkfile "$1"; }
	tk() { # tk <file> <id> <relates>
		printf -- '---\nid: %s\ntitle: "%s"\ncreated: 2026-12-03\nintent: %s intent.\nrelates: [%s]\n---\n' "$2" "$2" "$2" "$3" | hd "$1"
	}
	printf -- '---\nid: direction-001\ntitle: "D"\ncreated: 2026-12-03\nintent: D.\nrelates: []\n---\n' | hd "$H/hub/docs/directions/001-d.md"
	printf -- '---\nid: epic-001\ntitle: "E1"\ncreated: 2026-12-03\nintent: E one.\nrelates: [direction-001]\n---\n\n## Tasks\n\n| Task | Repo | Depends on |\n|---|---|---|\n| s1:adr-0001 | s1 | — |\n| s1:task-001 | s1 | — |\n| s1:task-002 | s1 | s1:task-001 |\n| s2:task-001 | s2 | s1:task-004, task-005 |\n\n## Amendment, 2026-12-03: one more\n\n| Task | Repo | Depends on |\n|---|---|---|\n| s1:task-003 | s1 | — |\n\n## Amendment, 2026-12-03: not a manifest\n\n| id | Task |\n|---|---|\n| s1:task-009 | x |\n\n## Amendment, 2026-12-03: task-002 waits on nothing now\n\n| Task | Depends on (replaces) |\n|---|---|\n| s1:task-002 | — |\n' | hd "$H/hub/docs/epics/001-e.md"
	printf -- '---\nid: epic-002\ntitle: "E2"\ncreated: 2026-12-03\nintent: E two.\nrelates: [direction-001]\n---\n\n## Tasks\n\n| Task | Repo | Depends on |\n|---|---|---|\n| s1:task-001 | s1 | — |\n| s1:task-006 | s1 | — |\n| s1:task-004 | s1 | — |\n' | hd "$H/hub/docs/epics/002-e.md"
	tk "$H/hub/docs/tasks/005-h.md" task-005 direction-001
	printf '%s\n' "- task-005 — implemented 2026-12-02 — evidence: built" | hd "$H/hub/docs/tasks/LEDGER.md"
	printf -- '---\nid: adr-0001\ntitle: "A"\ncreated: 2026-12-03\nrelates: []\n---\n' | hd "$H/s1/docs/adr/0001-a.md"
	tk "$H/s1/docs/tasks/001-a.md" task-001 hub:epic-001
	tk "$H/s1/docs/tasks/002-b.md" task-002 hub:epic-001
	tk "$H/s1/docs/tasks/003-c.md" task-003 hub:epic-001
	tk "$H/s1/docs/tasks/004-d.md" task-004 hub:epic-002
	tk "$H/s1/docs/tasks/006-f.md" task-006 hub:epic-002
	tk "$H/s1/docs/tasks/009-x.md" task-009 hub:epic-001
	tk "$H/s1/docs/plans/001-p.md" plan-001 task-003
	printf '%s\n' "- task-004 — implemented 2026-12-02 — evidence: built" "- task-006 — done 2026-12-02 — effect: seen" | hd "$H/s1/docs/tasks/LEDGER.md"
	tk "$H/s2/docs/tasks/001-a.md" task-001 hub:epic-001
	tk "$H/s2/docs/tasks/002-b.md" task-002 hub:epic-001
	printf -- '---\nid: probe-2026-12-03-other\ntitle: "o"\ncreated: 2026-12-03\nstatus: open\nrelates:\n  - task-002\n  - task-001\n---\n' | hd "$H/s2/docs/probes/probe-2026-12-03-other.md"
	printf -- '---\nid: probe-2026-12-03-work\ntitle: "w"\ncreated: 2026-12-03\nstatus: open\nrelates:\n  - task-001\n---\n' | hd "$H/s2/docs/probes/probe-2026-12-03-work.md"
	cp -R "$H/s1/docs" "$TMP/s1docs0"

	out=$(cd "$H/hub" && "$SP" frontier)
	has "47a the summary counts sibling rows" "$out" '^frontier  workspace · 2 rows · epic 2 · sibling 4 · '
	has "47b an amendment table headed Task is in the count" "$out" '^epic      epic-001  Tasks in s1, s2 (4/4 open) → '
	hasnt "47c an ADR manifest row is not listed" "$out" 's1:adr-0001'
	hasnt "47d an amendment table not headed Task is not read" "$out" 's1:task-009'
	has "47e an unplanned sibling Task: its class there, worked there" "$out" '^task      s1:task-001  unplanned → /plan -C s1 · under epic-001 · task-001 intent.$'
	has "47f a (replaces) table clears its dependencies" "$out" '^task      s1:task-002  unplanned → /plan -C s1 · under epic-001 · '
	has "47g an open probe holding it shows as resume, its own probe first" "$out" '^task      s2:task-001  resume probe-2026-12-03-work → bottom-up -C s2 · under epic-001 · '
	has "47h a built dependency there and here frees it" "$out" '^task      s2:task-001  resume'
	has "47i an amendment row, its unimplemented Plan" "$out" '^task      s1:task-003  plan-001 unimplemented → /implement -C s1 · under epic-001 · '
	has "47j manifest order under the Epic" "$(printf '%s\n' "$out" | awk '$1 == "task" { printf "%s ", $2 }')" '^s1:task-001 s1:task-002 s2:task-001 s1:task-003 $'
	hasnt "47k a Task in two Epics is listed once, under the first" "$(printf '%s\n' "$out" | grep -c 's1:task-001 ')" '^2$'
	has "47l the rows follow their Epic row; an Epic whose open Tasks are listed or awaiting lists none" "$(printf '%s\n' "$out" | awk '$1 == "epic" || $1 == "task" { printf "%s ", $1 }')" '^epic task task task task epic $'
	out=$(cd "$H/hub" && "$SP" frontier --awaiting)
	has "47m an awaiting sibling Task only with --awaiting" "$out" '^task      s1:task-004  awaiting an observed effect → observe -C s1 · under epic-002 · '
	printf '%s\n' "- task-004 — reopened 2026-12-03 — not built after all" >>"$H/s1/docs/tasks/LEDGER.md"
	sed 's/| s2:task-001 | s2 | s1:task-004, task-005 |/| s2:task-001 | s2 | s1:task-004, task-005, task-007 |/' "$H/hub/docs/epics/001-e.md" >"$TMP/e1" && cat "$TMP/e1" >"$H/hub/docs/epics/001-e.md"
	out=$(cd "$H/hub" && "$SP" frontier)
	has "47n an unbuilt dependency there, and one named nowhere here, wait" "$out" '^task      s2:task-001  waits on s1:task-004, task-007 · resume probe-2026-12-03-work → '
	has "47o reads wrote nothing there" "$(diff -r "$TMP/s1docs0" "$H/s1/docs" | grep -v 'reopened' | grep -c '^[<>]')" '^0$'
	has "47p tree lists the amendment row" "$(cd "$H/hub" && "$SP" tree epic-001)" '^  s1:task-003  task-003'
	has "47q export keeps one workspace (adr-0010)" "$(cd "$H/hub" && "$SP" export epic-001)" '"class":"Tasks in s1, s2"'
}
hub_tests

# check-graph.py (conventions -> Batch check): links are judged after every id is known.
check_graph_tests() {
	CG=$(cd "$(dirname "$0")/../conventions/scripts" && pwd -P)/check-graph.py
	command -v python3 >/dev/null 2>&1 || { echo "== check-graph skipped (no python3)"; return; }
	echo "== check-graph"
	G=$TMP/graph
	rm -rf "$G"; mkdir -p "$G/docs"
	gfm() { mkdir -p "$(dirname "$G/$1")"; printf -- '---\nid: %s\ntitle: "x"\nrelates: [%s]\n---\n' "$2" "$3" >"$G/$1"; }
	gfm docs/directions/002-d.md direction-002 ""
	gfm docs/tasks/001-t.md task-001 "direction-002, adr-0001"
	gfm docs/adr/0001-a.md adr-0001 "task-001, probe-2026-10-01-why"
	gfm docs/probes/probe-2026-10-01-why.md probe-2026-10-01-why "probe-2026-10-02-pm"
	gfm docs/product/probes/probe-2026-10-02-pm.md probe-2026-10-02-pm ""
	gfm docs/archive/directions/001-old.md docs/archive/directions/001-old.md "gone-999"
	out=$(python3 -I "$CG" "$G"); st=$?
	has "cg1 a forward link to an ADR, a probe or a product probe resolves" "$out" '^OK — 6 artifacts'
	[ $st = 0 ] && ok "cg2 clean exits 0" || no "cg2 clean exits 0" "$out"
	hasnt "cg3 an archived doc's own links are not checked" "$out" 'gone-999'
	gfm docs/tasks/003-t.md task-003 "adr-0009"
	out=$(python3 -I "$CG" "$G"); st=$?
	has "cg4 a real broken link is still reported" "$out" '^docs/tasks/003-t.md: adr-0009 — not in this repo$'
	has "cg5 a real gap is still reported" "$out" '^task: missing numbers \[2\]'
	[ $st = 1 ] && ok "cg6 breaks exit 1" || no "cg6 breaks exit 1" "$out"
}
check_graph_tests

echo "$pass passed, $fails failed"
[ "$fails" -eq 0 ]
