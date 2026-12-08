---
name: security-and-hardening
description: In-depth security workflow for code that touches untrusted input, authentication, sessions, external services, or personal data. Use when building or reviewing a login flow, input handler, file upload, webhook, API integration, or anything storing PII; when triaging dependency-audit findings; or when a feature needs threat modeling before implementation. Goes deeper than the standing rules in rules/security.md — this is the process, those are the non-negotiables.
---

# Security and Hardening

`rules/security.md` lists what to never do. This skill is the process for everything that list doesn't cover by itself: finding the trust boundaries in a new feature, reasoning about what can go wrong before writing the control, and triaging findings once something's already shipped. Run it whenever a change crosses a trust boundary — not just when the word "security" appears in the request.

## Threat-model first, control second

A control added without first asking "how would this be attacked" is a guess. Before hardening anything:

1. **Map the trust boundaries.** Where does data cross from untrusted to trusted? HTTP requests, form fields, file uploads, webhooks, third-party API responses, message queue payloads, and model output if an LLM is in the loop. Trust follows who *wrote* the value, not which channel delivered it — a filename on a shared volume or another process's environment variable is exactly as untrusted as a form field if an attacker can influence it.
2. **Name what's worth stealing or breaking.** Credentials, PII, payment data, admin actions, money movement, availability.
3. **Run STRIDE over each boundary, as a quick lens not a ceremony:**

   | Threat | Ask | Typical control |
   |---|---|---|
   | Spoofing | Can someone impersonate a user or service? | Authentication, signature verification |
   | Tampering | Can data be altered in transit or at rest? | Integrity checks, parameterized queries, TLS |
   | Repudiation | Can an action be denied after the fact? | Audit logging of security-relevant events |
   | Information disclosure | Can data leak? | Encryption, field allowlists, generic error messages |
   | Denial of service | Can it be overwhelmed? | Rate limiting, input size caps, timeouts |
   | Elevation of privilege | Can a user gain rights they shouldn't have? | Authorization checks on every request, least privilege |

4. **Write the abuse case next to the use case.** "User can upload an avatar" needs "user uploads a file that isn't an image" as a first-class test, not an afterthought.

If you can't name the trust boundaries for a feature, don't start hardening it — most real breaches trace back to a design gap, not a missing escape call.

## Boundary-specific checks

**Auth and sessions.** Hash passwords with bcrypt/scrypt/argon2, never roll your own. Session secret comes from the environment. Cookies are `httpOnly`, `secure`, `sameSite: lax` or `strict` with a bounded `maxAge`. Authorization is checked on every request against the *specific resource* — authenticated isn't the same as authorized (IDOR: user A hitting `/orders/<B's id>`).

**Input and uploads.** Validate at the boundary against a schema (allowlisted shape, lengths, enums) and let downstream code trust only the parsed, typed value. For uploads: allowlist MIME types, cap size, and verify content bytes when it matters — the extension proves nothing.

**Server-side fetches (SSRF).** Any URL a user influences (webhooks, import-from-URL, link previews, image proxies) can be aimed at an internal service. Allowlist scheme and host, resolve all DNS records and reject private/reserved ranges including the cloud metadata address (`169.254.169.254`), and forbid redirects. This still has a DNS-rebinding gap between check and use; for high-risk surfaces pin the resolved IP.

**Headers and CORS.** Security headers (CSP, HSTS, X-Content-Type-Options) on every response; CSP starts from `default-src 'self'` and gets tightened, not loosened. CORS is an explicit origin allowlist from config — never `*` combined with credentials.

**Dependencies and supply chain.** Run the package manager's native audit against the committed lockfile before every release. Triage by reachability (is the vulnerable path actually in a runtime/build/deploy path you use), not CVSS score alone. Never run a forced auto-remediation (`npm audit fix --force` or equivalent) unreviewed — it can cross declared version ranges. A clean audit only means "no *known* advisory matched" — it doesn't catch a newly malicious or typosquatted package; review new dependencies' maintenance history and lockfile diffs on their own.

**LLM-touching features.** Model output is untrusted input — never pipe it into `eval`, a shell, SQL, or `innerHTML` without validating against a schema first. A fetched page, PDF, or user message in context can carry injected instructions; the system prompt is not a security boundary, so enforce permissions in code, not in the prompt. Keep secrets and other tenants' data out of the context window entirely.

**Personal data.** Hardening asks "can an attacker read it"; privacy asks "should we even hold it." Classify fields as PII/sensitive/non-personal as you add them, collect against a stated purpose (not "might be useful later"), set a retention window with a deletion path that actually reaches backups and analytics copies, and gate third-party sharing (including to an LLM vendor) on consent.

## Triaging a finding

For a reported or scanner-found issue: reproduce it, confirm which boundary and asset it touches (use the table above), fix at the boundary rather than patching the one call site that got reported (grep for every other caller of the same unguarded path), and add the abuse case as a regression test before closing it out.

## Common rationalizations

| Rationalization | Reality |
|---|---|
| "It's an internal tool" | Internal tools get compromised too, and attackers target whichever boundary is weakest, not whichever one is public. |
| "We'll harden it after it ships" | Retrofitting a security control is far more expensive than building it in, because by then other code depends on the gap. |
| "The framework handles it" | Frameworks give you tools (escaping, parameterization). They don't use them for you if you bypass the helper. |
| "The audit passed, so the dependency is safe" | The audit matches known advisories. It says nothing about a newly malicious or typosquatted package added last week. |
| "It's just LLM output, it's text" | That text can be a SQL statement, a shell command, or a script tag the moment it reaches an interpreter. |
| "We'll handle data deletion manually when asked" | Manual erasure misses backups, caches, and analytics copies almost every time. If the schema can't locate a user's data, the request can't be honored. |

## Red flags

- A delete/move/overwrite whose target path comes from a payload or another process's input, guarded only by a shape check
- Authorization checked at the endpoint but not against the specific resource ID in the request
- A server-side fetch of a user-supplied URL with no host allowlist
- Secrets or full system prompt placed inside an LLM's context window
- A dependency audit finding deferred with no reason or review date recorded
- "Delete my account" that flips a flag while the row (and its backups) persist

## Verification

- [ ] Trust boundaries for the feature are named, with STRIDE run against each
- [ ] Every protected endpoint checks authorization against the specific resource, not just authentication
- [ ] All external input validated against a schema at the boundary
- [ ] Any server-side URL fetch is allowlisted against SSRF
- [ ] Native package-manager audit run against the committed lockfile, findings triaged by reachability
- [ ] Any LLM-facing surface treats model output as untrusted and keeps secrets out of context
- [ ] Personal data touched by the change has a stated purpose, retention window, and working deletion path
