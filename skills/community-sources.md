# Community sources

External repos this project treats as reference libraries: places to periodically check for skills, rules, agents, or commands worth porting in. Never auto-merged — see the `review-community-sources` skill.

Each entry: repo, what we draw from it, last-reviewed ref and date.

## cursor/plugins — pstack

- URL: https://github.com/cursor/plugins/tree/main/pstack
- Draws: skills (`skills/pstack/skills/*`)
- Last reviewed: `4d765844c6c93c170ea776e338068c78f9d56030` (2026-12-03)

## cursor/plugins — cursor-team-kit

- URL: https://github.com/cursor/plugins/tree/main/cursor-team-kit
- Draws: skills (`cursor-team-kit/skills/*`)
- Last reviewed: `f9be7aa00c2b2bf4b13562143a6918445e06b99d` (2026-10-18)

## mattpocock/skills

- URL: https://github.com/mattpocock/skills
- Draws: skills (`skills/engineering/*`, `skills/productivity/*`, `skills/misc/*`; skip `skills/deprecated/*`, `skills/in-progress/*`)
- Last reviewed: registered, not yet reviewed — baseline ref `49dd158d1076134a641b33efb035946536778336` (2026-10-18)

## humanlayer/skills — show-me

- URL: https://github.com/humanlayer/skills/blob/main/plugins/show-me/skills/show-me/SKILL.md
- Draws: skill content (the `pr` skill's Summary-section visuals come from here; see `skills/engineering/pr/CREDITS.md`)
- Last reviewed: unknown — predates this tracked list; review on next pass to establish a ref and date

## morluto/rea

- URL: https://github.com/morluto/rea
- Draws: skills (`.agents/skills/reverse-engineer-anything`; see `skills/engineering/reverse-engineer-anything/CREDITS.md`)
- Last reviewed: `a6a2527ade0fb115358194e29a0538ec9af45846` (2026-11-11)

## addyosmani/agent-skills

- URL: https://github.com/addyosmani/agent-skills
- Draws: skills (`skills/*/SKILL.md`; adapted, not ported verbatim — our copies drop its plugin/multi-host packaging and shared-reference-sync machinery, since we're Claude Code only)
- Last reviewed: `57d90c8b288b6d87787e6451f24af6e095ef4488` (2026-12-08) — sourced `accessibility-engineering`, `security-and-hardening`, `performance-optimization`; `observability-and-instrumentation` and `documentation-and-adrs` still unreviewed

## DannyMac180/skills

- URL: https://github.com/DannyMac180/skills
- Draws: skills (`<skill-name>/SKILL.md`; standalone, no plugin infra to strip)
- Last reviewed: `d31bdc9679ff2e51677981c2d6781cf53669a4f0` (2026-12-10) — sourced `be-delusional` (see `skills/engineering/be-delusional/SKILL.md` frontmatter credits; same concept also proposed, not yet implemented, in cursor/plugins issue #1376)
