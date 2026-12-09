---
name: facilitated-waterfall-observe
description: Closes work awaiting an observed effect from evidence on the real system. Takes one awaiting Task (or a probe held open by an effect leg), reads where its Effect check says the effect shows, drives the effect on the live system when use has not produced it, and leaves exactly one ledger line — done, effect not achieved, or checked. Drives and records; never fixes. Use when the frontier lists Tasks awaiting an observed effect, when asked whether something built is actually working in use, or to run an evidence pass.
---

Take one piece of built work whose effect has not been seen yet, look where that effect would show on the live system, bring the effect about yourself when use has not, and record what you found. One pass, one line. Read `conventions` for the ledger lines, the Effect check format and the commit step.

**Governing decision:** adr-0014 (and adr-0003, adr-0004 under it). An agent may write `done` or `effect not achieved` from evidence on the real system, whether use produced it or the agent drove it. Every look leaves a line. The pass drives and records; it never fixes.

`sp` lives at `~/.agent-skills/facilitated-waterfall/scripts/sp`; test that file. Without it, read the ledgers and frontmatter by hand and append the line yourself, in the same format.

## Phase 1 — Take one item

- **A Task id** → confirm it is awaiting: `sp export <id>` returns the Task and its subtree, so select it — `sp export <id> | jq '.artifacts[] | select(.id == "<id>")'` — and read `frontier.class` `awaiting an observed effect` — subtree members off the frontier carry `frontier: null`, so guard the field when filtering the subtree, or list the class with `sp frontier --awaiting` instead. Other states route elsewhere: a `done` Task is closed, an `effect not achieved` one is `bottom-up`'s trigger, an unbuilt one goes to `/plan` or `/implement`, and a `blocked` one waits for the operator.
- **A probe id** → see *A probe's effect leg* below.
- **Nothing named** → `sp frontier --awaiting` and take the first `awaiting` row, in the order listed (requested, never checked, then the oldest look).

Then read, by section:
- the Task's **Goal** and **Effect check** (`sp show <id> Goal "Effect check"`), and any `## Amendment` sections (`sp outline <id>` lists them);
- the **build date**: the Task's latest `implemented` line, or the latest of its Plans' lines (the selected entry's `.ledger`; `sp tree <id>` lists the Plans, whose entries carry their own). The evidence window opens there — when a line's date is coarse, open it at the build commit's own stamp (`git log --date=iso-strict` on the latest build commit), because the window's bound is a stamp, not a date; when the doc was amended after the build, `git log -1 -- <plan file>` returns the amendment, not the build, so constrain `git log --since/--until` to the build-date window and target the **code** the plan's Steps touched for the true stamp; and when the check's **Earliest** names more than one precondition (a build plus an operator flip, config change or drill), the window opens at the *last* precondition's own stamp — the commit that landed it — not at the build date: the in-between rows are the system running its pre-flip shape, and reading them as evidence of the effect (or its absence) dilutes the measurement; the build date is the bound only for a single-precondition check; and when the item already has a `checked` line — this is a re-measurement, not a first look — the window opens at that line's window end, not the build date: consecutive `checked` lines must be composable, and opening at the build date re-reads the rows the earlier pass already counted, double-counting a slow effect (when the earlier line's window end and the last precondition's stamp disagree, take the later).
- each Plan's **Verification** (`sp show <plan-id> Verification`), to know what the mechanics already showed;
- the Task's earlier `checked` lines in `docs/tasks/LEDGER.md`: where the last pass looked, and what it was missing.

## Phase 2 — Settle the effect check

When the Task carries an `## Effect check` (or an `## Amendment, …: effect check`), use it as written.

Otherwise, work one out from the Goal and the code the build touched: where the effect would show in normal operation (**Where**: a store, route, log or command), what counts as **Seen**, what counts as **Not achieved**, and the **Earliest** real opportunity. Append it to the Task as `## Amendment, YYYY-MM-DD: effect check` with those four bullets, plus one line saying an `observe` pass derived it and from what. This amendment is the one edit a pass makes to a committed Task (`conventions` → Artifact formats), and the next pass reuses it. Run `sp check <id>`.

The Where is a place normal operation writes to. A test, a Verification step or the implemented line measures the mechanics. When the Goal truly has no effect beyond its Verification, say so in the amendment and write `checked` with "no effect beyond Verification: the operator decides whether this Task is done or abandoned".

## Phase 3 — Read the evidence

Read the Where first, for use the system produced inside the window: after the build date, up to now. When that use already shows the effect or its failure, it is the evidence; go to Phase 4.

Otherwise **drive the effect** (adr-0014 §1):
- Bring about the cheapest real instance of the event the Effect check names, on the live system the Task changed: fire the real job, call the real route, trigger the real restart, start the real run. Restarting services, applying a recorded fix and starting another system's work are allowed when the event needs them (§3).
- Note the instance before you read: its id, its time, and what you did to cause it. Then read the same Where for it.
- Never count as evidence: a scratch copy or test fixture, a replay of the Verification steps, the test suite, or a restated `implemented` line.
- When the Effect check says the event must not be driven, or the event is out of your reach (a human at a console, a credential you lack, a wait no act can shorten), do not drive. Write `checked` naming the act that is missing (§4).

- **Drive, never fix.** Change the system's state the way use would (a row written, a job fired, a service restarted). Leave its code and config as they are: a failure is recorded, not repaired (§2).
- **Negative checks need provenance, and present zeros are values** (`bottom-up/references/verifying-live-effect.md`). "No X in the log" counts when the log exists and belongs to the process. A `0` with no null marker is the system's own number.
- **Read durable records for transient artifacts.** A control file a run unlinks when it finishes (a stop file, a lock, a marker) is normally absent afterwards. Query the durable column the same code writes instead (a run row's `stop_requested` / `outcome`, the summary line in the run's own output).
- **Prove a removal with the same store's before.** When the build deleted a gate, a window or a filter, the store's own rows *before* the build stamp are the counterfactual: the refusal rows it used to write, how many, and the timestamp of the last one, which pins the switchover. Pair that with the in-window absence.
- **Measure the check's Not-achieved as its own read, not a corollary of the Seen.** A `done` needs none of the **Not achieved** conditions to hold, and each is established on its own store read. A disjunct phrased *the new class preempts / crowds out / starves a lower-priority class* is answered by **composition**: count the lower-priority class's own in-window runs (a victim that ran at all is not starved) and the new class's share of the pool it enters — picked *less* is the priority working, picked *never* while it had work is the defect. Report both numbers before calling the whole effect.
- **Record what you counted.** Note the command or query, the window, and what you filtered: rows counted, rows that match, rows dropped and why. That filter goes into the line. When two stores record the same act (the caller's wake log and the callee's own record), match them 1:1 within a small time tolerance and report both totals; count and name rows matched on one side only as another caller's traffic.
- **The operator's word is evidence.** When the operator tells you in this session that they saw the effect, the line records it as the operator's. An operator act that lands as a commit in the repo (a flag flip, a config change, an armed drill) is the same: it is the window's precondition, not a driven instance — read the store for what the system did after the commit, mark the reading `used`, and name the operator's commit in the line as the window's bound.

## Phase 4 — Write exactly one line

| What the reading showed | Line |
|---|---|
| The effect, as the check's **Seen** describes it, on the live system inside the window | `sp ledger done <task-id> "<what was seen> — <store/path>, <window>[; driven: <instance id, time>]"` |
| The check's **Not achieved**: the event happened, used or driven, and the effect did not follow | `sp ledger not-achieved <task-id> "<what was seen> — <store/path>, <window>[; driven: <instance id, time>]"` |
| Neither: the event could not be driven, or only part of the effect showed | `sp ledger checked <task-id> "looked at <where>, <window>; <what is still missing>"` |

Mark a driven instance `driven:` in the line, the way the operator's word is marked as the operator's.

When a Seen clause is a disjunction — a close with one of the ledger verbs, *or* a suspension on a block — one shown arm satisfies the clause: write the line on the arm that showed, and name that arm in the text. A suspension or block arm is terminal for the pass: the item's fate is settled (it sits on its block for the operator), and there is no further observation to make on that clause — do not wait for a close the check does not require.

**A `checked` line names the act that is missing:** what would bring about the event, why you could not, and who can (the operator at the console, a holder of the credential). When the event is structurally unreachable — a queue tier that is never picked while the higher tiers always have work — say so: "not yet" and "cannot yet unless X changes" send the next session to different work.

**In an overseer carry, the closing move follows the line.** `done` and `effect not achieved` close on commit and end. A `checked` line whose missing act is only the operator's — a decision, not a timer — ends the line `undriven: <the act>` and closes the run with `protocol block` carrying that line as the question: `wait` is wrong (time cannot settle an act only the operator can take), and a bare end is wrong (the picker re-measures on the next wake a state nothing in the run can change). Sequence: write the `checked` line **before** the block — `sp ledger checked` only takes an item still in the `awaiting` class, and the block moves it out of it. The block's `--probe` must be an **open** probe: when the Task's own probe is `reconciled` (frozen), first mint a new working probe (frontmatter `status: open`) that carries the measurement's Findings and the open question, then block the item with it — a block on the frozen probe dies, and the question would be left without a carrier. Commit every ledger file the block wrote with the step's `protocol commit` (`overseer-carrier-run` → block).

**`done` requires all of these;** when one is missing, write `checked` and say which:
- the line describes something the Plan's Verification and the implemented line do not;
- the evidence comes from the live system, produced by use or driven by you, and a driven instance is marked;
- the line names a store or path and a window;
- the whole effect showed, and none of the check's **Not achieved** conditions hold (each refuted by its own read, Phase 3). A partial effect takes `checked`, plus the `## Amendment` record `conventions` sets for a partially observed effect.

A Task that serves a Story (its `relates` chain reaches `docs/product/stories/`) is judged against the Story's Outcome: append `— story-NNN Outcome: met | not met` to the done or not-achieved text.

**Record a failure as found.** A failure becomes the `effect not achieved` line, `bottom-up`'s trigger, naming the failure precisely. The pass ends there, so the evidence describes the system as you read it.

Confirm the line landed: read it back from the kind's LEDGER.md, or check the row in `sp frontier` (it gains the `checked DATE` marker); the Task file has no Ledger section for `sp show`. Then commit the ledger line and any amendment as one batch (`conventions` → Commit), and nothing else from this pass. In a repo where `docs/` is not tracked, say so, and leave the line on disk.

## A probe's effect leg

Given an open probe whose only remaining work is an unrun effect leg (an Open question or Pending block waiting on real use), do the same reading for that leg. Then:
- append a dated block under the probe's **Findings** with what you read, where, the window and the filter;
- update that **Open question**: answered with the evidence, or still open with what is still missing;
- leave the probe's ledger and status to `bottom-up`'s Phase 5. When `bottom-up` routed you here, it runs Phase 5 next in the same session; otherwise the next `bottom-up` session on the probe does.

## Report

In a few lines: the item, the check used (as written, or derived and appended), where you looked and the window, what you counted, the line written, and the next item on `sp frontier --awaiting`. For an `effect not achieved` line, name `bottom-up` with that line as its trigger.

## Rules

- One pass, one item, one line.
- When the shared `docs/<kind>s/LEDGER.md` already holds another session's uncommitted lines (common in unattended runs, whose ticks write block lines), commit the amendment path-scoped, leave the ledger line in the working tree, and say so; `sp` reads the working tree, and the line survives a later revert.
- Evidence comes from the live system, used or driven; Verification results stay on the implemented line; the pass drives and records, and never fixes.
- Unattended runs (overseer, a background job) follow the same rules. A question only the operator can answer, such as "is this effect still wanted?", goes into the `checked` line as what is still missing. In an overseer carry, a `stop:` at the pass's closing boundary defers the Phase 4 line: the evidence and the proposed line in full go into the stop Findings block and the next wake writes it (see `overseer-carrier-run` → the wait note).
- A Task receives the Phase 2 amendment when it has no check, and no other edit.
