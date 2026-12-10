---
name: no-prose
description: "Audit unstructured agent-facing prose (AGENTS.md, CLAUDE.md, skills, rules, architecture docs), replace enforceable claims with code, types, lints, or tests, and prune what's left by testing whether removing it actually hurts. Use for /no-prose."
disable-model-invocation: true
metadata:
  credits:
    skill: no-prose
    author: Lauren Tan
    organisation: Cursor (pstack plugin)
    url: "https://github.com/cursor/plugins/blob/main/pstack/skills/no-prose/SKILL.md"
---

# No prose

Audit unstructured agent-facing text in scope, replace enforceable rules with executable code, types, lints, or tests, and keep only prose that proves its value when removed.

This repo doesn't have pstack's `poteto-mode` eval harness (the 3-condition, 3-replicate, cross-vendor-judge blind ablation in its `eval.md` playbook). Step 3 below runs a lighter one-task, two-arm version with plain subagents instead — real signal, much less machinery. If a full rigorous ablation is ever worth the cost for a high-stakes doc, say so explicitly rather than assuming this lighter pass is equivalent.

Scope defaults to the repository root, or to the directories and files the caller names.

## 1. Inventory and classify

List every unstructured agent-facing file in scope: `AGENTS.md`, `CLAUDE.md`, `.cursor/rules/**`, `.claude/skills/**` or this repo's `skills/**`, `rules/**`, and architecture or spec docs. For a multi-file audit, record each file's byte size before and after. Classify each individual claim, not just whole files, into one of:

- restates code or types an existing compiler check or type signature already makes true
- mechanically enforceable but not yet enforced
- irreducible judgment call

## 2. Enforce first, delete dead prose

Apply `principle-encode-lessons-in-structure` before pruning anything.

1. Delete claims that restate code, types, package scripts, or a rule an existing linter or compiler check already enforces.
2. Convert the remaining mechanically-enforceable claims into types, typed APIs, a lint whose error message names the replacement, or a test. Verify each new check actually fails on a real violation before deleting the prose it replaces. Never leave the prose sitting next to the check once the check exists.
3. Never delete an operational, runtime, or security rule on the strength of a speculative plan for code you haven't inspected or written yet. Keep operational, risk, and policy guardrails until the enforcing code exists and passes.
4. Shrink always-on root files (`AGENTS.md`, `CLAUDE.md`) to concise survivors that no check can catch. Move task-specific judgment calls into on-demand skills or path-scoped rules instead of leaving them in always-on root files.

If nothing survives step 2, or the file under audit is short and its only survivors are a few unencodable operational or policy lines, stop here and report plainly — skip step 3's ablation and the byte-count writeup below.

## 3. Ablate what's left

For prose that survived step 2 as a judgment call, test whether it's pulling weight instead of assuming it is.

1. Pick one real, representative task from this codebase that the surviving prose is supposed to influence, with a checkable outcome (a rubric, a test that should pass, a behavior that should or shouldn't appear in the diff).
2. Run it twice as two fresh, isolated subagents given the identical task prompt and nothing else different:
   - **With**: the current file including the surviving prose.
   - **Without**: the same file with that prose stripped.
3. Compare the two outputs against the checkable outcome. Also check whether the "with" run's transcript ever actually used the prose — text that sat in context unread is not evidence it matters.
4. Keep the prose only if "without" measurably did worse (missed the behavior, failed the rubric, needed a correction the "with" run didn't). Otherwise delete it — a survivor that makes no observable difference on a task it was written for isn't worth its bytes.
5. For anything genuinely too high-stakes or ambiguous to settle with one task (a security posture, a merge-authority rule), say so and leave it rather than forcing a one-task verdict; that's the case where pstack's heavier multi-replicate harness would actually be justified.

## 4. Report

List, per file: bytes before/after, claims deleted outright, claims converted to code/types/lints/tests (with what replaced each), and claims kept with the ablation result that justified keeping them. Call out anything left unresolved per step 3.5.
