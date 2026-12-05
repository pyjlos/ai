# Firstmate tooling

Config templates for [firstmate](https://github.com/kunchenguid/firstmate) homes. Firstmate's own `config/` directory is gitignored per-workstation by design (credentials and quota differ per machine), so nothing in it syncs across workstations on its own. This directory is the canonical, version-controlled copy of the pieces that are actually portable — a person's dispatch policy, not machine-specific tuning.

## `crew-dispatch.json` — model routing policy

Same tiers as [`rules/model-routing.md`](../../rules/model-routing.md): Haiku for trivial mechanical edits, Sonnet as the default for ordinary/ambiguous work, Opus reserved for genuinely heavy problems (ambiguous architecture, security-sensitive design, expensive-to-unwind decisions).

To apply on a workstation, copy it into that firstmate home's config directory:

```bash
cp tooling/firstmate/crew-dispatch.json "$FM_HOME/config/crew-dispatch.json"
```

(`$FM_HOME` defaults to the firstmate checkout itself if unset — see firstmate's `docs/configuration.md`.)

After editing the policy, update the copy here too and re-copy it to each workstation — there's no automatic sync, this is a manual two-way template.

## What's not here

`config/startup-memory-budget` (a context-budget number tuned to each machine's actual capacity) and project-registry data (`data/projects.md`, auto-rebuilt from whatever's cloned on that workstation) are intentionally left out — they're machine-specific, not policy.

## `patches/` — fixes to firstmate's own tracked files

Config templates above are for `config/`, which firstmate itself gitignores per-workstation. But `AGENTS.md`, `bin/`, and `.agents/skills/` are *tracked inside the firstmate checkout*, with `origin` pointing at upstream `kunchenguid/firstmate` — a remote we don't control. A local fix to one of those files (e.g. removing a doc redundancy) has no automatic path to another station until there's a personal fork in between.

`patches/` is the stand-in until that fork exists: each fix is saved as a plain diff with an entry in `patches/INDEX.md`. On another station, ask Claude to check this directory and apply anything not yet reflected in that checkout.
