---
name: no-comments
description: "Audit every comment in scope, delete the ones that add no signal, and replace the rest with real enforcement where that's cheap. Use for /no-comments, or when asked to purge, clean up, or audit comments in a diff or file."
disable-model-invocation: true
metadata:
  credits:
    skill: no-comments
    author: Lauren Tan
    organisation: Cursor (pstack plugin)
    url: "https://github.com/cursor/plugins/blob/main/pstack/skills/no-comments/SKILL.md"
---

# No comments

Audit every comment in scope and leave only the ones that earn their place: a hidden constraint, a workaround for a specific bug, a non-obvious invariant. Delete the rest. For a kept comment that claims a constraint, replace the prose with real enforcement — a type, lint, test, or assertion — wherever that's cheap, and fall back to prose only when it isn't.

This repo doesn't have pstack's `comment-sicko` subagent or its `/architect` command. This version runs the same adversarial pass with a plain subagent, and reaches for the `why` skill where pstack would reach for `/why`.

## Scope

The caller's files or diff if given. Otherwise the diff against the base branch (default `main`), including the working tree.

## Steps

1. Spawn one read-only subagent over the scope. Brief it: "Hunt every comment. For each, verdict delete or keep, with file:line and a one-line reason. Delete: restates the code below it, narrates the diff ('added X', 'removed Y'), a stale TODO/FIXME, commented-out code, or a warning ('IMPORTANT', 'do not remove') that cites no reason. Keep: states a genuinely non-obvious constraint — a hidden dependency, a workaround for a specific bug, an invariant invisible from the code itself. Don't touch application logic, only report." Pick its reasoning effort by diff size, per `model-routing.md`: low for a small or obvious diff, higher for a large or ambiguous one.
2. Review the report yourself before acting on it:
   - Reject any edit the subagent proposed outside comments.
   - Reject a **keep** that only asserts without evidence. Trace it: grep the symbol's usages, check nearby tests, check `git log -S '<text>'` for the commit that added it, or run the `why` skill on it when the trail needs the full commit/PR record. If nothing turns up what it's protecting, it's a delete.
   - Reject a **delete** of a comment that documents a real constraint on something you can't see from the diff alone (another file's expectation, a known upstream bug, a security or compliance requirement) — move it to step 4 instead.
   - If a delete is still ambiguous after tracing, delete it. `pragmatic.md` already says to omit a comment when removing it wouldn't confuse a future reader; that bias applies to auditing existing comments the same way it applies to writing new ones.
3. Delete every accepted delete directly.
4. For every accepted keep that states a constraint rather than just explaining code: find the cheapest real enforcement available in this codebase's stack — a type that makes the illegal state unrepresentable, a lint rule, a test that fails when the constraint breaks, or a runtime assertion. Propose it and wait for approval before applying, since this changes behavior, not just comments (`workflow.md`'s stopping conditions). On approval, add the enforcement, then delete the comment. If no cheap enforcement exists, or the constraint is about something genuinely outside this codebase's control (an external API's undocumented behavior, a third-party quirk), leave the comment and say why.
5. Report: comments deleted (count), comments kept and why, enforcements proposed and applied, and any constraint left as prose because no cheap enforcement exists.

This is the same pass `code-review` runs in miniature as its comment-audit sub-agent. Reach for this skill directly when the ask is only about comments; reach for `code-review` when it's part of a full review.
