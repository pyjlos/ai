---
name: why
description: "Use for \"why does X work this way\", \"why we picked Y\", design rationale, regressions, postmortems, or data-backed thresholds. Returns a cited read on decisions and tradeoffs from the commit and PR record, not from reading the code's current behavior. Use how for current runtime behavior instead."
disable-model-invocation: true
metadata:
  credits:
    skill: why
    author: Lauren Tan
    organisation: Cursor (pstack plugin)
    url: "https://github.com/cursor/plugins/blob/main/pstack/skills/why/SKILL.md"
---

# Why

Answer from the record, not the code: read the commits and PR discussions that introduced the target and each later change, and other sources if the trail is thin. Cite what the authors wrote, mark your own inferences as inferences, and say what the record does not answer.
