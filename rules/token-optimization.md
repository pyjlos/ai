# Token optimization

Match effort and context volume to what the task actually needs. These rules
are about shaping prompts, context, and output — [`model-routing.md`](model-routing.md)
owns which model/reasoning tier to use.

## Context management

- Include only background that bears directly on the task; don't paste a whole
  file, log, or doc when a section or a grep result answers the question.
- When pointing at a bug or a spot to change, name the exact file, section, or
  error rather than describing it in prose and letting the agent search for it.
- Summarize or compress large tool output (long logs, large file reads) before
  it re-enters context, instead of carrying it forward verbatim across turns.
- Prefer a targeted query or `grep` over a full-file read when only a few lines
  are relevant.

## Structure for caching

- When content is reused verbatim across calls (a system prompt, a scaffold,
  shared reference material), put it first and keep it byte-identical across
  invocations. Put per-call dynamic content last. Stable prefixes are what
  make prompt caching actually hit.
- Don't interleave dynamic state (timestamps, live counts) into otherwise-static
  boilerplate — it breaks the cache on every call for no benefit.

## Progressive disclosure over always-loaded bulk

- Keep root-level instruction files (`CLAUDE.md`, `AGENTS.md`) thin: safety
  rules, identity, and pointers to detail — not the detail itself.
- Move enumerable detail (exact command lists, schemas, reference tables) into
  a skill or doc loaded only at its trigger, not inlined into something read
  every session regardless of relevance.
- When the same list exists in two places (an always-loaded file and a
  triggered skill), that's a drift risk, not redundancy for safety's sake —
  delete the inline copy and point at the one owner.

## Session hygiene

- Start a new session per topic; don't let a long-running conversation about
  one thing carry unrelated context into the next topic.
- When an agent goes off track and the fix is known, revert/undo rather than
  stacking corrective prompts on top of a polluted context.
- Checkpoint progress (commits, written artifacts) so a long task can resume
  from a clean low-context state instead of carrying the whole trajectory.

## Avoid uncontrolled loops

- A polling or supervisory loop that repeatedly re-scans state for work is a
  silent token sink. Prefer event-driven triggers (webhooks, file watches,
  explicit wake signals) over fixed-interval polling.
- If polling is unavoidable, cap it: a hard iteration limit and a stop
  condition, not an open-ended loop.
