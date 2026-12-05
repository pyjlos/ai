# Known local patches to firstmate's own tracked files

Firstmate's shared tracked material (`AGENTS.md`, `bin/`, `.agents/skills/`) lives
inside the firstmate checkout itself, not in `~/.claude/` or this repo — so it
doesn't ride `scripts/install.sh`. Every workstation's firstmate `origin` is the
upstream template (`kunchenguid/firstmate`), which we don't have write access to,
so a local fix made on one station doesn't reach the others on its own.

Until there's a personal fork each station tracks instead of upstream directly,
record fixes here as plain `git apply`-able diffs. On another workstation, ask
Claude to check this directory and apply any patch not yet reflected in that
station's checkout.

| Patch | Applies to | Status |
|---|---|---|
| `harness-list-pointer.diff` | `AGENTS.md` section 4 | applied locally on this station (2026-12-04), not upstreamed |

## Applying a patch on a new station

```bash
cd ~/repos/firstmate   # or wherever that station clones it
git apply ~/repos/ai/tooling/firstmate/patches/<name>.diff
```

If it doesn't apply cleanly, the target file has likely drifted (e.g. an
upstream sync changed the same section) — read the patch's intent and make the
equivalent edit by hand rather than forcing it.

## When this stops being needed

If a personal fork of firstmate is ever set up as the tracked remote, retire
this directory: fixes land there via normal commits/PRs instead, and every
station gets them through firstmate's own `/updatefirstmate`.
