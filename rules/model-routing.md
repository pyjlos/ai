# Model routing

Match model cost to task weight. Default to the cheapest model that can do the job correctly; escalate only when the task needs it.

## Tiers

- **Main conversation (the one talking to the user): Sonnet.** This is the default for direct back-and-forth, planning, and ordinary implementation work.
- **Delegated work (subagents, workers, background tasks): Sonnet.** Delegation is for parallelism or context isolation, not an automatic downgrade — a worker doing real implementation needs the same capability as main.
- **Opus: reserved for heavy tasks only.** Use it for genuinely hard problems — ambiguous architecture decisions, subtle correctness bugs, security-sensitive design, or anything where a wrong call is expensive to unwind. Escalate to Opus deliberately and say why; don't default to it "to be safe."
- **Haiku: cheap, bounded, mechanical work only.** Simple lookups, formatting, or classification tasks with a narrow, checkable output. Do not use it for anything requiring judgment.

## Rules

- Pick the tier before starting, not after a cheaper model struggles — if the task is clearly heavy (multi-file architectural change, security review, hard debugging), start on Opus rather than escalating mid-task.
- Never downgrade a task's model tier silently to save cost if it changes the correctness of the output — report the cost/quality tradeoff and let the user decide.
- When spawning multiple subagents for parallel work, keep them at the same tier as a single agent would need for that work — splitting a task doesn't make each piece easier.
- State which tier a task is running at when it's non-default (e.g. escalating to Opus, or a background task on Haiku), so the choice is visible, not silent.

## When in doubt

Ask: *would a wrong answer here be expensive to find and fix later?* If yes, that's Opus territory. If the task is mechanical and the output is trivially checkable, that's Haiku territory. Everything else is Sonnet.
