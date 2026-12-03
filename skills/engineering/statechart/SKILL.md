---
name: statechart
description: "Build a TLA+ model of a system that moves between states — a product flow, a protocol, a service — and render it as a Mermaid statechart showing the shortest path to each state that breaks a rule. Use for \"statechart this\", modeling a protocol or state machine, showing a bug as a path through states, finding implicit state machines (status enums, flag combinations, lifecycle fields) during PR review, or auditing an existing codebase for impossible states and missing transitions."
disable-model-invocation: true
metadata:
  credits:
    skill: statechart
    author: Lauren Tan
    organisation: Cursor (pstack plugin)
    url: "https://github.com/cursor/plugins/blob/main/pstack/skills/statechart/SKILL.md"
---

# Statechart

The chart shows how a system moves between states, in the words of the person who reads it. That person, the reader, decides whether the behavior is right.

## Scope of this port

pstack's own `statechart` skill ships a TypeScript toolchain (a TLC driver, a Mermaid renderer, and a view-module contract) that turns a TLA+ spec and a hand-written view into `chart.mmd` and a bug-path report automatically. That toolchain isn't vendored here: pstack carries no upstream license, and this repo's skills never bundle executable code, only `.md` methodology. Treat the steps below as the method, not an automated pipeline — running it means writing and executing the TLA+ spec and TLC config yourself with whatever TLA+ tooling is available (the TLC model checker), then hand-deriving the Mermaid chart and the bug-path report from TLC's output. That is materially more manual work than pstack's pipeline; say so up front when scoping the task.

## Discovery mode: finding the state machine when none is written down

Use this mode for "review this PR for implicit state machine bugs" or "audit this codebase for impossible states" — when nobody has written a `.tla` spec yet. Every section below this one assumes the states and transitions are already known; this mode produces that model as its own input, then hands off unchanged to "Write the spec" below.

Input is a path (a file, a directory, a set of files) or a diff/PR reference. Discovery has no reliable static detector — this repo's skills never bundle executable code (see "Scope of this port" above), and judging which fields form a state machine is inherently a reading task. Do it by reading, not by writing a script.

### What counts as implicit state

Scan the input for these four shapes. Each one is a signal to record, not a verdict — note the candidate and keep scanning rather than stopping to judge it.

- Status/lifecycle enums: a field whose values are read in `if`/`switch`/`match` branches to decide what happens next (`order.status`, `user.state`, `job.phase`).
- Boolean-flag combinations treated as compound state: two or more booleans on the same entity where behavior depends on a specific combination (`isPaid && isShipped`, `isDraft && !isPublished`) — this is a state machine the author never named.
- Nullable-field groups only valid together: fields that are null together or populated together, where the pairing itself is the invariant (`cancelledAt` implies `cancelledBy`, `refundId` implies `refundedAt`).
- Call-ordering constraints: methods or endpoints that assume a prior call already happened (`init()` before `use()`, `connect()` before `send()`), enforced only by convention or a comment.

For a diff/PR input, read the full files the diff touches, not just the changed hunks — the hunk shows what moved, not what the surrounding state machine already allows.

### Clustering into candidates

Group findings that share a variable, an entity, or a call sequence into one candidate state machine; an unrelated enum on a different entity is a separate candidate. Record, per candidate: the variable(s) involved, the states as the code expresses them, and the transitions the code performs — grep for writes to the field/flags, not just the reads that branch on them.

### Ranking candidates by bug risk

Rank candidates with this heuristic. It is documented here because it is this skill's own judgment call, not a formal method, and it has known weaknesses stated below.

- Missing-case proxy: count the distinct states/combinations the data can actually take (from the type, enum definition, or observed assignments) against the states the code's branches explicitly handle (`if`/`switch`/`match` arms, type guards). A gap here means some reachable state has no code path that accounts for it — the strongest signal, since it points at a state nothing was written to handle.
- Fan-in: count distinct call sites (functions, files, or endpoints) that read or write the field/flags. Higher fan-in means more places an invariant can be broken independently of the others.
- Churn: run `git log` (`--since=<window>` for a time box, or scoped to the file/symbol) on the code holding the state. Code that changed recently or often is more likely to have introduced a gap than code that has been stable.

Treat these as a ranking, not a weighted score: a candidate with a missing-case gap outranks one without, regardless of its fan-in or churn, since the gap is itself evidence of an unhandled state. Use fan-in and churn to break ties among candidates that all show a gap, or to order candidates when none shows an outright gap. State the reasoning for each candidate's position when reporting — don't print bare numbers.

Known weaknesses of this heuristic, to state alongside the ranking: it is an LLM reading code, not a prover. It can rank a well-handled state machine as risky because the handling is spread across files outside what was read, and it can miss a real gap that is silently absorbed by a default or fallback branch that doesn't look like an explicit case. The ranking tells a reviewer where to look first; it does not establish that a candidate is actually buggy — only the TLC run below does that.

### Handing off to the existing pipeline

For the top-ranked candidate(s) — usually one, rarely more than two; use judgment on how many are worth a TLC round — turn the discovered states and transitions directly into a TLA+ spec using the same method "Write the spec" below already describes:

- The discovered states become the spec's state variable domain.
- Each discovered transition (a write site found while clustering) becomes one named `Next` action.
- Any field/flag pairing found to be must-hold-together becomes an INVARIANT.

From there, run the existing pipeline exactly as written in "Run TLC and read its output", "Translate the trace into a chart", and "Hand off" below, with no changes: run TLC, read the counterexample trace, translate it into the Mermaid chart, and report it. Discovery mode does not get a second report format.

### Output for discovery mode

Report, in order:

1. The ranked candidate list: each candidate's variable(s)/entity, the states/transitions found, and the one-line reason for its rank, per "Ranking candidates by bug risk" above.
2. For each candidate actually run through TLC, the same report "Hand off" below specifies: the Mermaid chart, and for each broken rule, the rule, the reader's sentence for it, and the numbered path TLC reported.
3. Which candidates were found but not run through TLC, and why — usually: ranked lower, out of scope for this pass.

## Write the spec

- Write each rule the reader agrees to as an INVARIANT. A rule can be about a screen, a result, a stored value, or a message. If the model has no variable for a rule, add the variable. Never weaken a rule to make it hold.
- Write `Next` as a disjunction of named actions, such as `YouPressPlay \/ YouPressStop`. An unlabeled disjunction makes every step show up as `Next` in TLC's output, which is useless for narration — name each action.
- A state with no step out breaks `NoDeadlock` (or `CHECK_DEADLOCK`, when that name is already taken by another invariant or property), even when it is a correct end state. Add an explicit action that is true only in end states and changes nothing, e.g. `Done == phase \in {"paid", "failed"} /\ UNCHANGED vars`.

## Run TLC and read its output

Run TLC against the spec and config. On a rule violation, TLC prints a counterexample trace: the sequence of states and actions that reaches the violation. That trace is the shortest-path bug report for this port — read it directly rather than through a report-generation step, since none is vendored here.

Keep the model's constants small, or add a CONSTRAINT: TLC explores past a rule violation rather than stopping at it, so an unconstrained model can run without end once a bug is found.

## Translate the trace into a chart

This is the part pstack's `view` module and Mermaid backend automate; do it by hand here:

- Pick the reader's words for each model state (e.g. "Paying" rather than the raw variable assignment). Keep variable names out of the labels.
- Pick the reader's words for each action/step (e.g. "you press play" rather than the TLA+ action name). Two actions that read the same to the reader should share one arrow label.
- When a step only fires under some condition, name that condition in the reader's words, in brackets: `you press play [while the file loads]`.
- Write the chart as Mermaid `stateDiagram-v2` syntax by hand, marking any state TLC's trace shows breaking a rule.
- Aim for roughly 20 arrows or fewer — collapse or omit steps a reader doesn't need (resets, call-in-flight states with no observable effect) rather than drawing every TLC transition.

## Hand off

Show the Mermaid chart as a `mermaid` code block. For each rule that breaks, give the rule, the reader's sentence for it, and the path TLC reported, numbered. Say what the model and chart leave out, and give the TLA+ spec and config so the check can be rerun.

When the model describes real code, replay the bug path against the real code — a test or a live repro, one step per action. If the bug doesn't occur, treat the model as wrong until proven otherwise.
