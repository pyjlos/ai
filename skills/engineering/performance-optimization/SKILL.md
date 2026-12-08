---
name: performance-optimization
description: Finds and fixes the actual performance bottleneck instead of guessing. Use when asked to make something faster, when performance regressions are suspected, when profiling reveals a hot path, when N+1 queries or slow endpoints show up, or whenever a proposed optimization hasn't been measured yet — including when the fix looks obvious from reading the code.
---

# Performance Optimization

Performance work without measurement is guessing, and guessing adds complexity that doesn't pay for itself. The loop is always: measure → identify the actual bottleneck → fix that one thing → re-measure → keep or revert. Skipping the first or last step is how a codebase accretes "optimizations" that never measurably helped.

**Don't run this skill speculatively.** If there's no reported slowness, no SLA, and no profiling evidence, there's no bottleneck to fix yet — see `ponytail` for the YAGNI case against premature optimization.

## 1. Measure a baseline

Pick the metric that matches the complaint — don't substitute a metric that's easier to produce. For user-facing latency: p95/p99 response time or Core Web Vitals (LCP ≤2.5s, INP ≤200ms, CLS ≤0.1 are "good" thresholds). For throughput: requests/sec at a fixed error rate. For a specific slow operation: wall-clock time for that operation under realistic input size.

Use the same measurement method for baseline and every re-check: same command, same cache state (cold vs warm matters — don't baseline cold and verify warm), same load. Run it more than once; a single sample can't be compared against noise.

## 2. Identify the bottleneck, don't assume it

Follow the symptom to the right tool instead of guessing:

- **Slow page load** → check the network waterfall for TTFB and render-blocking resources before touching anything client-side.
- **Sluggish interaction** → profile the main thread for long tasks (>50ms), don't assume it's the component you're looking at.
- **Slow API endpoint** → check the database query log and `EXPLAIN ANALYZE` the actual query before adding an index on a guess. A `Seq Scan` where you expected an index, a bad row estimate (stale stats — run `ANALYZE`, not an index), or a `Sort` node above the scan each point to a different fix.
- **All endpoints slow at once** → suspect connection pool exhaustion or resource contention, not per-endpoint logic. The tell: time spent waiting for a connection, not executing, while the database shows mostly idle sessions.
- **Intermittent slowness** → suspect GC pauses, lock contention, or an external dependency, not the code path itself.

Common causes worth checking by default: N+1 queries (one query per row instead of a join/include), unbounded list endpoints with no pagination, a cache key missing an input the response actually depends on (serving one tenant's data to another), unnecessary re-renders from a new object/function reference created every render pass.

## 3. Fix exactly the thing step 2 found

Change one thing at a time. If three plausible fixes exist, land and measure them separately — a single number after three simultaneous changes can't be attributed to any one of them.

- Database: fix the query shape (join instead of per-row fetch) before reaching for an index; when an index is the right call, match it to the query's actual filter/sort columns.
- Caching: only for something expensive to produce *and* read far more than it's written. Cache key must include every input the response varies on. State the staleness window up front — an unbounded cache is a correctness bug waiting to be found.
- Connection pools: raising `max` relocates the queue to the database instead of removing it. Find what's holding connections first (a missing `release`/`close`, a long transaction) before resizing.

## 4. Re-measure — keep or revert, no third option

| Result vs. baseline | Action |
|---|---|
| Past the threshold, tests still green | Keep. Record the before/after numbers in the commit. |
| Inside measurement noise | Revert. |
| Worse | Revert. |
| Improved, but a test went red | Revert — correctness isn't negotiable for a performance win. |

**"No measurable change" is a revert, not a keep.** The temptation is to leave it in because it's already written and feels harmless. It isn't: it's maintenance burden with no payoff, forever. Log reverted attempts somewhere visible (PR description, a `PERF.md`) — the main cost of not recording them is someone re-trying the same dead idea next quarter.

## 5. Guard the win

Once a fix lands, protect the metric it improved: a CI budget check (bundle size, Lighthouse score, a benchmark assertion) for reproducible regressions, and/or field monitoring (RUM p75) if the surface is user-facing enough to need it. If either guard later fires, that's a new baseline — restart at step 1 rather than patching blind.

## Common rationalizations

| Rationalization | Reality |
|---|---|
| "This optimization is obviously faster" | If it wasn't measured, it's a guess with extra confidence. Profile first. |
| "The query is slow, add an index" | Read the plan first — the index may already exist and be unusable, or the real problem is the query shape. Every index also taxes every future write. |
| "It didn't help much, but it doesn't hurt" | It costs maintenance forever for a return of zero. Revert it. |
| "We already wrote it, may as well keep it" | Sunk cost. The measurement doesn't know how long the change took to write. |
| "Just cache it" | Caching something already cheap, or read as often as it's written, adds a staleness bug and a network hop for nothing. |
| "Raise the pool size" | That moves the queue somewhere less visible. Find what's holding connections before resizing anything. |

## Red flags

- A change labeled "optimization" with no before/after numbers attached
- An index added with no query plan shown before and after
- Several changes landed and measured together, so no single one can be attributed
- A cache key that omits an input the response depends on (tenant, locale, viewer)
- A "win" that required a test to be loosened, skipped, or deleted to pass

## Verification

- [ ] Before and after numbers exist for the same metric, measured the same way
- [ ] The improvement exceeds run-to-run noise, not just the mean
- [ ] A reverted attempt stays reverted and is recorded, not silently kept
- [ ] Existing tests still pass — the win didn't come from skipped work
- [ ] The improved metric has a CI budget or field monitor that would catch a regression
