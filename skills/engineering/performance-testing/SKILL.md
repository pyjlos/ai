---
name: performance-testing
description: Find a service's baseline load and breaking-point threshold by running an escalating series of load tests against a web frontend or backend API. Use when the user wants to load-test, benchmark, or stress-test a page or endpoint, asks "how much traffic can this handle", or wants to find where a service starts failing or degrading.
---

# Performance testing

Measure a service under increasing load to find two numbers: the **baseline** (latency/throughput/error rate at the load the user actually expects day to day) and the **threshold** (the load level where error rate spikes, latency blows past the user's SLO, or the service stops responding). Never run a single fixed load level and call it done - escalate until you find the threshold or hit the user's stated safety ceiling.

See [REFERENCE.md](REFERENCE.md) for per-tool command syntax and output parsing.

## Step 1: Frontend or API?

Ask first, since the tooling and the metrics that matter differ:

- **Web frontend** (page load, browser-facing): metrics are page load time, Time to Interactive, Largest Contentful Paint - tools in this family render and execute the page.
- **Backend API** (REST/gRPC endpoint): metrics are requests/sec and response latency under concurrent connections - tools in this family fire raw HTTP requests without a browser.

Don't guess from the URL alone; a REST endpoint and a marketing page need different tools and different escalation axes (concurrency/RPS vs. browser runs).

## Step 2: Detect available tools

Check what's already installed rather than assuming:

- API: `command -v ab wrk hey k6 siege`
- Frontend: `command -v lighthouse`; also check for `lighthouse-ci`/`lhci` and any Lighthouse config already in the repo (`lighthouserc.js`, `.lighthouserc.json`)

Then:

- **Exactly one capable tool found** (anything other than `ab` alone): use it, and say which one and why (e.g. "found `wrk`, using it for connection-level concurrency control").
- **Multiple candidates found**: ask the user which to use rather than silently picking one. Mention the trade-off in a sentence (e.g. `hey` has simpler flags, `k6` scripts multi-step scenarios, `wrk` handles the highest connection counts).
- **Nothing beyond `ab` found, or nothing found at all**: fall back to `ab` (Apache Bench). If it isn't installed either, tell the user it's the default and point them at how to get it (`apache2-utils` / `httpd-tools` package) rather than installing it yourself.
- **Frontend with no Lighthouse available**: say so and ask whether to install it (don't install without asking) or fall back to a simpler timing method (`curl -w` timing fields against the page, run repeatedly) and say that's a cruder substitute for real browser metrics.

## Step 3: Interview before running anything

Never fire a request before this is answered. Ask in one message, skipping anything already given:

1. **Target** - exact URL(s)/endpoint(s) to hit.
2. **Method** - GET, POST, etc. (API only).
3. **Auth / headers** - API keys, bearer tokens, cookies, custom headers needed to get a real (non-401/403) response.
4. **Request body** - payload for non-GET requests, and content type.
5. **Expected normal load** - the concurrency or RPS this service actually sees day to day. This becomes the baseline measurement.
6. **SLO** - the latency and/or error-rate bar they care about (e.g. "p95 under 300ms", "error rate under 1%"). This is what "degrading" means for their service; without it you can only report numbers, not judge them.
7. **Safety ceiling** - the maximum load level they're comfortable generating, so a shared or production service doesn't go down without consent. If they don't have one in mind, propose a conservative one (e.g. 2-3x the stated expected load) and confirm before using it.

If the target is shared infrastructure, production, or anything the user doesn't clearly own, confirm they have permission to load-test it before proceeding - this is destructive to anyone else relying on it at the time.

## Step 4: Run the escalation

Build an increasing series of load levels along the axis the tool controls (concurrency for `ab`/`hey`/`wrk`/`siege`, VUs for `k6`, sequential runs for Lighthouse). A reasonable default series: start at or below the user's stated expected load, then roughly double at each step (e.g. 0.5x, 1x, 2x, 4x, 8x... of expected load), stopping at whichever comes first:

- the stated safety ceiling, or
- a load level where error rate spikes, latency crosses the stated SLO, or the service stops responding (the threshold).

Run the step at or nearest the user's expected load first and label it the **baseline** result. Keep each individual run short enough to iterate (tool defaults or a modest fixed request count/duration are fine) but long enough to be stable - don't trust a run of a handful of requests.

Record, per level: concurrency/RPS requested, requests/sec achieved, mean/p50/p95/p99 latency, error rate (non-2xx responses, timeouts, connection failures), and raw tool output path if you saved it.

Stop escalating as soon as you hit the threshold or the ceiling - don't keep piling load onto a service that's already failing.

## Step 5: Report

Report a table, one row per load level, with: load level, requests/sec, mean/p50/p95/p99 latency, error rate.

Then summarize in prose:

- **Baseline**: the metrics at the user's stated expected load.
- **Threshold**: the load level where it broke the SLO or started erroring, and what broke first (latency or errors). If the ceiling was reached without a break, say explicitly "not reached within the stated ceiling of X" - do not imply a threshold you didn't observe.
- Any caveat that affects trust in the numbers (tool default settings used, run was short, target machine was also running other load, etc.) per the `benchmark-checklist` skill if you're reporting this as a finding rather than raw exploration.
