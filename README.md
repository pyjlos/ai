# AI Config

Agents, commands, rules, and skills for Claude Code (and optionally GitHub Copilot / Amazon Q / Codex CLI).

Install once, available in every project.

---

## Repo structure

```
agents/          Specialist agent personas (22 agents across 5 categories)
  ai/            AI architecture, prompt engineering, Claude Code config
  devops/        Docker, Kubernetes, CI/CD, Terraform, observability
  qa/            Code review, testing, debugging, chaos engineering
  software-architecture/  System design, API design, AWS, distributed systems
  software-development/   Python, Go, TypeScript, Java, SQL, Bash

commands/        Slash commands — multi-step workflows you invoke with /command-name
  /handoff       End a session cleanly, produce a resume artifact
  /resume        Pick up where you left off in a new session
  /review-pr     Parallel code review of a GitHub PR (pragmatic + security + ponytail)

rules/           Behavioral constraints loaded into every Claude session
  workflow.md        Research → Plan → Execute → Review (mandatory phases)
  pragmatic.md       Write the simplest code that works
  security.md        Hardcoded secrets, injection, auth — non-negotiable
  testing.md         Test behaviour not implementation
  git.md             Conventional commits, branch naming, PR hygiene
  continuity.md      Handoff and resume protocol
  model-routing.md   Cost-optimized model tiers (Sonnet default, Opus for heavy, Haiku for mechanical)

scripts/
  install.sh     Installer — copies everything into your tool's config directory

plugins.txt      External Claude Code plugins (marketplace source + plugin id),
                 installed via `install.sh --with-plugins`

skills/          Reusable skill definitions (invocable via the skills system)
templates/       Starter templates (CLAUDE.md, outputs structure, tasks)
evals/           Eval harness template — clone into a project to verify agent outputs
```

---

## Install

Run the installer once. It copies agents, commands, rules, and skills into the right config directory for your tool.

```bash
bash scripts/install.sh
```

Interactive — it will ask which tool and where to install. Or non-interactive:

```bash
bash scripts/install.sh --tool claude          # ~/.claude/
bash scripts/install.sh --tool copilot         # ~/.copilot/
bash scripts/install.sh --tool kiro            # ~/.kiro/
bash scripts/install.sh --tool codex           # ~/.codex/ + ~/.agents/skills/
```

Codex CLI has no equivalent of Claude's rules-with-imports or slash commands: rules are inlined directly into `~/.codex/AGENTS.md` (with `~/.codex/config.toml` raising Codex's file-size limit to fit them), agents become Codex's native `~/.codex/agents/<name>.toml` format, and commands install alongside skills under `~/.agents/skills/` since that's the closest thing Codex still has to a slash command.

Add `--with-plugins` (Claude Code only) to also register and install every external plugin listed in `plugins.txt`:

```bash
bash scripts/install.sh --tool claude --with-plugins
```

**What it does for Claude Code:**

| What | Where |
|---|---|
| Agents | `~/.claude/agents/<name>.md` |
| Commands | `~/.claude/commands/<name>.md` |
| Rules | `~/.claude/rules/<name>.md` + imports added to `~/.claude/CLAUDE.md` |
| Skills | `~/.claude/skills/<name>/SKILL.md` |

Rules are automatically imported into `~/.claude/CLAUDE.md` so Claude loads them at the start of every session. The installer is idempotent — safe to re-run after adding or updating files.

---

## How to use

### Agents

Agents are specialist personas. Invoke them when you want Claude to reason from a specific domain perspective.

In Claude Code chat:

```
use the solution-architect agent to design a multi-tenant SaaS platform
use the code-reviewer agent to review src/api/users.py
use the python-agent to refactor this service for type safety
```

For parallel tasks — Claude can spawn multiple agents simultaneously:

```
use the docker agent and kubernetes agent together to containerize and deploy this service
```

See `agents/README.md` for the full catalog and prompting tips.

---

### Commands

Commands are multi-step workflows. Invoke them with `/command-name`.

**`/review-pr <github-pr-url>`** — parallel code review of an open GitHub PR

```
/review-pr https://github.com/acme/widgets/pull/482
```

Spawns the `pragmatic-reviewer` and `code-reviewer` agents in parallel, applies the `ponytail` skill itself for a decision-ladder/shortest-diff pass, and adds domain-specialist agents by changed-file path. Writes a report to `outputs/reviews/`.

**`/handoff`** — end a session cleanly

Run this before closing Claude. Produces a handoff file in `outputs/handoffs/<feature-name>/` capturing current phase, decisions made, what's done, what's next, and current test/lint state.

**`/resume [path]`** — pick up in a new session

```
/resume
/resume outputs/handoffs/jwt-refresh/handoff-jwt-refresh-fix-2026-04-04-17-30.md
```

Reads the latest handoff (or the one you specify), verifies current code state matches, then continues from the exact next action — no re-explaining needed.

---

**The outputs directory**

The `outputs/` directory is created automatically in whatever project you're working in — not in this repo. Add it to your project's `.gitignore` or commit it depending on whether you want a paper trail.

```gitignore
outputs/handoffs/     # ephemeral, don't commit
outputs/reviews/      # ephemeral, don't commit
```

---

## External tools

Some capabilities are worth pulling in from outside this repo rather than vendoring — usually because they ship a native binary, their own update channel, or a Claude Code plugin marketplace rather than a plain `SKILL.md`. These are tracked in `plugins.txt` (one `<marketplace-source> <plugin-id>` pair per line) and installed via `scripts/install.sh --tool claude --with-plugins`, which runs `claude plugin marketplace add` + `claude plugin install` for each entry.

Currently listed:

- **[Impeccable](https://impeccable.style/)** (`pbakaus/impeccable`) — design-quality hook for frontend work. Scans edited UI files for ~60 known "AI design slop" defaults (broken images, overflow, gradient text, contrast failures, design-system drift) and runs a deeper taste/rhythm pass at the end of a turn. Runs as deterministic pattern-matching, no LLM call or API key.

Two things this install step does *not* cover, because they're project state rather than machine state:
- **Restarting Claude Code** after a plugin install, to pick it up.
- **Per-project activation** — e.g. Impeccable's `/impeccable hooks on` writes into *that project's* `.claude/settings.local.json` and `.impeccable/config.json`. Run it once in each project you want the hook active in; it isn't something this repo can carry across machines for you.

To add another plugin: append a line to `plugins.txt` and a bullet above — no script changes needed.

---

## Rules

Rules are loaded automatically into every Claude session via `~/.claude/CLAUDE.md`. You don't invoke them — they're always active.

The most important one is `workflow.md`, which enforces four mandatory phases for every non-trivial task:

1. **Research** — read relevant code, clarify ambiguity
2. **Plan** — write concrete ordered steps, confirm if large
3. **Execute** — one logical change at a time
4. **Review** — lint → typecheck → tests must pass

Claude will not skip phases or jump straight to writing code.

See `rules/README.md` for what each rule enforces and when to load rules situationally.

---

## Workflow: picking the right tool per phase

`workflow.md` names the four phases; this maps each one to the specific agent or skill that fits it, so you're not guessing which tool to reach for mid-task.

**Research / discovery** — before you touch code:

```
use the research skill to find out how the competitor's rate limiter works
use the adr-research skill to compare Postgres logical replication vs Debezium for our CDC pipeline
```

`research` is for a factual question with a primary source; `adr-research` is for a system-design decision you'll need to write up and defend.

**Planning before code** — for work too big to hold in one session, or a decision that needs locking down first:

```
use the wayfinder skill to map out the auth-rewrite effort before anyone starts building
use the to-spec skill to turn this issue into a spec, then to-tickets to break it into tickets
```

**Implementation**:

```
use the tdd skill to build the retry logic test-first
use the python-agent to refactor this service for type safety
use the implement-spec skill to work through the tickets from to-tickets
```

Reach for `implement` / `implement-spec` when tickets or a spec already exist; reach for a language agent (`python-agent`, `go-agent`, `typescript-agent`, `java-agent`, `bash-agent`, `sql-agent`) when the work is scoped to one language and doesn't need a ticket trail; reach for `tdd` when you want the tests to drive the design.

**Review before a PR**:

```
use the code-review skill to review this branch against main on both Standards and Spec
use the interrogate skill to get adversarial parallel review on this diff before I open the PR
use the pr skill to write the PR body
```

`code-review` is the default two-axis pass. Reach for `interrogate` instead when the change is risky or you don't trust a single pass — it spawns reviewers across distinct adversarial angles (correctness, security, simplicity, spec fidelity) and sorts findings into Act On / Consider / Noted / Dismissed. Use `pr` last, to write up what survived review.

**Wrap-up**:

```
/handoff
/resume outputs/handoffs/jwt-refresh/handoff-jwt-refresh-fix-2026-04-04-17-30.md
```

Run `/handoff` before closing a session with work left to do; run `/resume` to pick it back up without re-explaining context.

---

## Adding your own agents, commands, or rules

1. Create a `.md` file in the appropriate directory
2. Add a YAML frontmatter block with `name`, `description`, and `model`
3. Re-run `bash scripts/install.sh --tool claude`

Agent frontmatter example:

```markdown
---
name: my-agent
description: Use for X when Y. Triggers on requests like "do Z".
model: claude-sonnet-4-6
---

You are a ...
```

The installer picks up all `.md` files (excluding `README.md`) automatically.
