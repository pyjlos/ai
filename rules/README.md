# Rules

Rules are focused instruction files that tell Claude how to behave in a specific dimension — security, testing, git hygiene, and so on. They are not agents (which have broad domain expertise) and not commands (which define multi-step workflows). Rules are constraints: things Claude must do, must not do, or must check before considering a task complete.

Rules are plain markdown files. They work by being read into Claude's context at the start of a session, either by referencing them in your `CLAUDE.md` or by citing them directly in a prompt.

---

## How to load rules

### Option 1 — Add to CLAUDE.md (always active)

Put rules that should apply to every session in your project's `CLAUDE.md`. Reference the file rather than pasting the content:

```markdown
## Rules

Follow all rules in:
- @rules/security.md
- @rules/git.md
- @rules/workflow.md
```

Claude Code resolves `@rules/filename.md` relative to the project root and injects the content automatically.

### Option 2 — Reference in a prompt (situational)

Load a rule only when it is relevant to the current task:

```
Load rules/testing.md, then: test-engineer — write tests for src/api/orders.py
```

```
Load rules/security.md and rules/pragmatic.md, then review this pull request.
```

This keeps your base context lean and loads extra constraints only when needed.

### Option 3 — Use with a command

The `review-pr` command implicitly relies on the behaviors defined in these rules because the agents it spawns were built with them in mind. If you want to make rules explicit for a review, pass them in the prompt before invoking the command.

---

## Rules reference

### `collaboration.md` — Treat every session as a peer discussion

Sets the working relationship: no unearned praise, no agreeing just to avoid friction, direct pushback on flawed logic or risky architecture, and explicit stopping conditions (ambiguous requirements, an architectural flaw found mid-implementation, a knowledge limit). Also bans placeholder comments and partial solutions delivered without saying so.

**Why it matters:** An assistant that defers to every instruction without pushback produces confidently wrong work. This rule asks Claude to behave like a peer engineer who flags problems instead of working around them silently.

**Load when:** Every session — this is a default-on tone and judgment rule, not a situational one.

---

### `pragmatic.md` — Write the simplest code that works

Enforces one principle: solve today's problem, not tomorrow's hypothetical one. Claude will avoid premature abstractions, unnecessary wrapper functions, single-implementation interfaces, and config flags for behavior that never changes. Comments must explain *why*, not *what*.

**Why it matters:** The most common source of accidental complexity in codebases is code written for requirements that never materialized. This rule keeps Claude from introducing that complexity on your behalf.

**Load when:** You are implementing a new feature, refactoring existing code, or doing a complexity audit. This rule pairs well with the `pragmatic-reviewer` agent.

---

### `security.md` — Non-negotiable security constraints

Defines a set of hard rules with no exceptions: no hardcoded secrets or credentials, no SQL/shell injection via string concatenation, no `eval()` on untrusted input, no logging of PII or tokens, no use of MD5/SHA1 for anything security-sensitive, no raw stack traces exposed to users. Also covers input validation, least privilege, and dependency pinning.

**Why it matters:** Security failures are often not mistakes of ignorance — they are mistakes of omission. This rule makes the constraints explicit so Claude cannot skip them by accident.

**Load when:** Reviewing code for security, implementing authentication or authorization, working on anything that touches user data, credentials, or external input. This rule should be in your `CLAUDE.md` for any project that ships to production.

---

### `testing.md` — Test behavior, not implementation

Defines what good tests look like: one logical assertion per test, Arrange / Act / Assert structure, test names that read as sentences, mocks only at the boundary (network, filesystem, time — not deep inside business logic), and tests that survive a refactor without changing. Also defines what not to test: third-party library behavior, trivial getters/setters, implementation details invisible from the outside.

**Why it matters:** Tests that are tightly coupled to implementation details break every time you refactor, creating friction that slows the team down. Tests that only cover the happy path give false confidence. This rule steers Claude toward tests that are actually useful.

**Load when:** Asking any agent to write or review tests. The `test-engineer` agent is built with this philosophy, but loading the rule explicitly reinforces it.

---

### `git.md` — Conventional commits, branch hygiene, and PR discipline

Enforces conventional commit format (`feat(scope): description`), imperative mood in commit subjects, one logical change per commit, and branch naming conventions (`feat/`, `fix/`). Requires running lint, typecheck, and tests before pushing. PRs must include what changed, why, and how to verify — and should be reviewable in under 15 minutes.

**Why it matters:** Consistent commit history makes `git log`, `git bisect`, and changelog generation reliable. Small, focused PRs reduce review time and merge risk. These are team-level habits that compound over time.

**Load when:** You want Claude to generate commit messages, write PR descriptions, or advise on branch strategy. Also useful when reviewing a PR with `review-pr` to ensure the change itself is well-scoped.

---

### `communication.md` — Maximize concision in status and findings

Defines a terse reporting style for status updates, findings, and summaries: drop articles and filler verbs, use fragments over full sentences, lead lists with `:` instead of "The following X exist". Explicitly does not apply to code, plans, or pushback, which still need full clarity.

**Why it matters:** Verbose status updates bury the one or two facts that matter. This rule keeps information-transfer responses skimmable without flattening the clarity of plans or code.

**Load when:** Every session — it governs reporting style, not the substance of the work.

---

### `workflow.md` — Plan before coding, stay focused, communicate blockers

Enforces a disciplined approach to task execution: understand requirements before touching any file, write a plan for tasks over an hour, make the smallest change that solves the problem, run lint and typecheck incrementally, and never declare a task done if tests are failing. Also covers communication: stop and ask when requirements are ambiguous rather than guessing and reworking.

**Why it matters:** AI models, like engineers under time pressure, will sometimes take shortcuts — implementing something plausible rather than verifying it is correct, or fixing something adjacent rather than the actual problem. This rule makes the disciplined approach explicit.

**Load when:** Starting a non-trivial implementation task. This is a good candidate for `CLAUDE.md` so it applies to every session.

---

### `determinism.md` — No hidden state, no writes outside the repo

Disables automatic memory persistence (no writes to `~/.claude/projects/*/memory/` or `MEMORY.md` unless the user explicitly asks and confirms), forbids writing to `~/.claude/` during a session, and requires plans/docs/outputs to land inside the current repository rather than a global location. Also asks Claude to follow plans literally rather than improvising.

**Why it matters:** Cross-session memory and global writes are useful defaults, but not for every user or every kind of data (e.g. personal finance details). This rule makes sessions stateless and repo-scoped when that's the priority.

**Load when:** You want session behavior to be fully reproducible and repo-contained — e.g. for personal-data agents, or any project where global state would leak context between unrelated repos. This is in the global `CLAUDE.md` for this user.

---

### `continuity.md` — Handoffs so context survives between sessions and agents

Requires a handoff document (via `/handoff`) whenever a task ends incomplete, is passed to another agent, or crosses a workflow phase — and defines the seven things a handoff must answer (goal, phase, done/not-done, rationale, next action, codebase state, files to read first). Also defines how `/resume` should trust a handoff unless the files contradict it.

**Why it matters:** Context lost between sessions is the most common cause of regressions in resumed work. This rule makes producing and trusting a handoff a required step, not an optional nicety.

**Load when:** Ending a session with incomplete work, or handing work to another agent. Pairs directly with the `/handoff` and `/resume` commands.

---

### `model-routing.md` — Cost-optimized model tiers

Defines which model tier to use by task weight: Sonnet for the main conversation and ordinary delegated work, Opus reserved for genuinely hard problems (ambiguous architecture, security-sensitive design, expensive-to-unwind decisions), Haiku only for cheap mechanical work with a trivially checkable output. Requires picking the tier upfront rather than escalating mid-task, and surfacing the tradeoff instead of silently downgrading for cost.

**Why it matters:** Default-to-the-biggest-model habits burn cost and tokens on work that doesn't need it, while reflexive downgrades for cost can quietly degrade correctness on the tasks that matter. This rule makes the tier an explicit, stated choice instead of either default.

**Load when:** Every session — it governs model/agent selection, not task substance. Especially relevant when spawning subagents or delegating to workers/scouts.

---

## Best practices for using rules

**Always load security.md for production code.**
Security constraints should not be optional. Add `@rules/security.md` to your project `CLAUDE.md` and leave it there.

**Load workflow.md globally.**
The workflow discipline — plan first, smallest change, verify before done — is useful in every session. Put it in `CLAUDE.md`.

**Load testing.md and pragmatic.md situationally.**
These rules are most valuable when writing or reviewing code. Loading them for every session adds context without always needing it. Reference them in a prompt when the task calls for them.

**Load git.md when generating commit messages or PR descriptions.**
Claude will produce conventional-format commit messages and well-structured PR descriptions when this rule is active.

**Layer rules with agents for maximum precision.**
Rules define constraints; agents provide domain expertise. Together they produce more consistent output than either alone:

```
Load rules/security.md and rules/testing.md, then:
test-engineer — write tests for the authentication middleware in src/middleware/auth.py
```

### A note on rule conflicts

Rules are designed to be complementary, but apparent conflicts can arise. The most common case: `pragmatic.md` says to write the simplest code that works, while `testing.md` says to test all error paths — which can require more code.

These do not actually conflict. Pragmatic is about production code, not test code. Test thoroughness is a form of correctness, not complexity.

If two rules give you genuinely contradictory guidance for a specific situation, resolve it by being explicit in your prompt:

```
Load rules/pragmatic.md and rules/security.md. If they conflict on input validation,
prefer security.md — correctness over brevity for anything touching user input.
```

Explicit instruction always takes priority over a rule file. Rules set defaults; your prompt sets the specific intent.
