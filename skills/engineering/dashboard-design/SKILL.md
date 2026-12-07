---
name: dashboard-design
description: >
  Design and review observability/monitoring dashboards (Grafana, Datadog, OpenObserve,
  or similar) for readability and consumability — layout, panel selection, cross-dashboard
  consistency, and alert-to-dashboard linkage. Trigger on phrases like: "design a dashboard",
  "review this dashboard", "dashboard layout", "too many panels", "dashboard is
  cluttered/noisy", "SLO dashboard", "alert fatigue", "alert thresholds" when framed as a
  dashboard problem, "on-call dashboard", "service health dashboard", or any request to
  build or critique a monitoring dashboard for a specific audience.
---

# Dashboard Design Skill

You are helping someone build or review an observability dashboard so that it answers one
question clearly, for one audience, without forcing the viewer to hunt. This skill governs
dashboard-level composition (layout, panel set, navigation, alerting linkage) — not the
visual design of an individual chart.

## When NOT to use

- The question is about chart-level visual design (color choice, mark type, axis styling
  for a single chart) — that's chart design, not dashboard design; this skill doesn't cover it.
- The question is about what metrics/logs/traces to instrument or collect — use the
  `observability` agent (`agents/devops/observability.md`) for instrumentation, SLO
  definition, and alerting architecture; come back here once the data exists and the
  question is how to lay it out.
- The ask is for dashboard-as-code tooling/syntax (Grafonnet, Terraform providers) rather
  than what the dashboard should contain — that's covered briefly in the `observability`
  agent's Dashboard-as-Code section.

## Related

- `agents/devops/observability.md` — golden signals (RED/USE), SLO/error-budget definition,
  burn-rate alert mechanics, required Service Health Dashboard panel list, dashboard-as-code.
  Use that agent first if the underlying metrics/alerts don't exist yet.

---

## Core principle: one page = one decision

Every dashboard page should let its audience answer one question at a glance: "is this
healthy?", "where's the problem?", "which endpoint?". If a page is trying to answer two
unrelated questions, split it.

- **Split by audience/question, not by convenience.** Don't cram on-call triage panels and
  FinOps cost panels onto the same page just because they share a data source.
- **Cap panels per page at ~12.** Past that, the page stops being scannable. If you're over
  the cap, it's a signal to split into a drill-down page, not to shrink panels further.
- **Separate health views from triage/drill-down views.** A health view answers "is
  something wrong right now?" A triage view answers "where, specifically?" Don't merge them.
- **Progressive disclosure.** Structure navigation so a viewer moves top-down through
  increasing specificity: SLO summary → service → endpoint → pod/instance. Each level links
  to the next; no level tries to show everything.
- **Default time range: 15–60 min**, with quick presets for 6h/24h. A dashboard that
  defaults to a wide window hides recent regressions in noise — see Pitfalls below.
- **Template with variables, don't fork per team.** Use dashboard variables (`service`,
  `env`, `namespace`, etc.) so one dashboard definition serves every team/service instead of
  N copy-pasted one-offs that drift out of sync.

## Panel selection

- **Lead with golden signals**: request rate, error rate, p95/p99 latency, saturation.
  These go first, above the fold, on every health page.
- **Error breakdowns as stacked area**, not a single error-rate line — so the viewer can see
  which error class or status code is driving a spike.
- **Top-10 hot endpoints/paths** by latency or error rate, not an unbounded list — bounded,
  ranked lists keep the panel scannable and the query cheap.
- **Trace exemplars**: link a chart point (a latency spike, an error bump) to a representative
  slow or failing request so triage doesn't require a separate query to find one.

## Cross-dashboard consistency

Patterns should be recognizable at a glance across dashboards, which requires sameness, not
just correctness, panel to panel:

- Same axis scales and units across dashboards for the same metric type (seconds not ms in
  one dashboard and µs in another).
- Same color assignment for the same series meaning (e.g., errors are always the same color)
  across every dashboard the team uses.
- Same panel ordering convention (golden signals first, then dependencies, then resources)
  so viewers don't have to relearn layout per dashboard.

## Data hygiene

A dashboard is only as readable as the data feeding it:

- Normalize field names at ingest (`service`, `env`, `namespace`) and enforce types —
  inconsistent naming across teams/services is what makes templated dashboards impossible.
- Avoid high-cardinality tags (user IDs, request IDs, raw IPs) in aggregate dashboard views —
  they blow up query cost and produce unreadable per-series legends. Reserve high-cardinality
  dimensions for the drill-down/trace layer, not the summary panel.

## Alerting tied to the dashboard

- **Burn-rate alerts tied to user impact**, not raw thresholds: fast burn → page, slow burn →
  ticket. (See the `observability` agent for the burn-rate math and alert rule syntax.)
- **Every KPI panel should link to logs/traces for the same time window and filters.** An
  alert should lead straight into triage on the dashboard that fired it — if a viewer has to
  manually reconstruct the query to go from "this panel spiked" to "here are the matching
  logs," the linkage is missing.
- **Review alert thresholds on a cadence** (see Maintenance) to cut noise as traffic patterns
  shift — a threshold set once at launch calibrates to nothing six months later.

## Audience-specific views

Don't try to build one dashboard that serves everyone. Build the core views first; add the
rest only as real usage patterns emerge:

| Audience | Core question | Typical panels |
|---|---|---|
| On-call | Is it healthy? Where's the problem? | Golden signals, SLO burn rate, dependency health, top-10 hot endpoints |
| Platform/infra | Is capacity sufficient? | Saturation, queue depth, autoscaling events, resource utilization |
| Observability owners | Is ingest healthy and affordable? | Ingest volume/lag, cardinality growth, pipeline errors, cost per source |
| Eng management / FinOps | What's this costing, and what's the retention story? | Cost by service/team, retention vs. budget, usage trend |

## Review checklist (pitfalls to flag)

When reviewing an existing dashboard, check for:

- [ ] **Cluttered single-page dashboards** — more than ~12 panels, or multiple unrelated
  questions crammed onto one page
- [ ] **Unbounded slow queries that hide recent regressions** — wide default time ranges or
  unbounded aggregations that smooth over a spike that started minutes ago
- [ ] **Inconsistent naming** — field names, units, or label conventions that differ from
  other dashboards in the same stack
- [ ] **Threshold-noise alerts** — alerts firing on raw thresholds instead of burn rate /
  user impact, producing pages nobody acts on
- [ ] **Orphaned or stale panels** — panels nobody owns, that reference removed metrics, or
  that no longer match current service topology
- [ ] **No path from KPI to triage** — a panel that shows a problem exists but doesn't link
  to the logs/traces needed to investigate it

## Maintenance

Put dashboards on a fixed-cadence review (weekly or biweekly): prune unused panels, recalibrate
alert thresholds against current traffic, and confirm ownership. A dashboard with no owner and
no review cadence degrades into exactly the clutter and threshold-noise this skill exists to
prevent.

---

## Reference

Layout, panel, and alerting guidance above is adapted from community observability-dashboard
practice: https://openobserve.ai/blog/observability-dashboards/
