---
name: accessibility-engineering
description: Audits an interface for WCAG 2.2 AA conformance and remediates what it finds. Use when auditing a page or component for accessibility, triaging axe/pa11y findings, investigating a reported a11y issue ("screen reader can't read this", "keyboard navigation broken"), or checking contrast/focus/labeling before shipping a user-facing change.
---

# Accessibility Engineering

Accessibility is a conformance requirement, not a polish pass. This skill audits an existing interface, triages what it finds, and remediates verified violations against WCAG 2.2 AA. It assumes the UI already exists; if you're building a component from scratch, apply accessible patterns (semantic elements, labeled inputs, visible focus) as you go rather than retrofitting afterward.

## Automated pass

Run whatever automated checker is already in the project's toolchain (axe-core, pa11y, Lighthouse's a11y category). If none exists, `npx @axe-core/cli <url>` is a reasonable default. Automated tools catch roughly a third of real issues — missing alt text, unlabeled inputs, contrast failures, ARIA misuse — and nothing about keyboard or screen-reader behavior. Treat a clean automated run as "no obvious violations," never as "accessible."

Group findings by severity before acting:

- **Critical** — blocks access entirely (empty buttons, missing alt text on informational images)
- **Serious** — makes content hard or impossible to use (low contrast, missing form labels)
- **Moderate** — causes confusion (skipped heading levels, redundant ARIA)
- **Minor** — cosmetic (missing `lang` on an inner element)

Verify each one against the live element before fixing it — automated tools produce false positives on dynamic content.

## Manual pass (mandatory, not optional)

**Keyboard:** tab through every interactive element and confirm focus is visible at each stop; activate buttons/links with Enter and Space; close dialogs with Escape; navigate lists with arrow keys where that pattern applies; confirm no element traps focus.

**Screen reader** (VoiceOver on macOS, NVDA on Windows): navigate by heading — is the structure logical, not just present? Navigate by landmark — are regions labeled? Navigate by link out of context — do link names make sense alone ("click here" fails this)? Fill out a form — are labels and validation errors announced? Trigger a dynamic update — is it announced via `aria-live`?

**Visual:** verify contrast (4.5:1 body text, 3:1 large text and UI components); zoom to 200% and confirm layout doesn't break; check `prefers-reduced-motion` disables non-essential animation; confirm touch targets meet 24×24 CSS px (WCAG 2.5.8) or have an exemption.

## Fixing violations

Fix in this order, stopping at the first one that resolves the issue:

1. **Native HTML first.** A `<button>` instead of a `<div onclick>`, a `<label>` instead of a floating span, semantic landmarks (`<nav>`, `<main>`) instead of generic `<div>`s. Native elements carry keyboard and screen-reader behavior for free.
2. **ARIA only as a bridge**, when no native element expresses the pattern (a custom combobox, a tab panel). ARIA attributes change what assistive tech announces, not what the browser does — you must still implement the keyboard behavior they imply.
3. **Re-run both automated and manual checks** on the fixed element before closing the finding.

## Common rationalizations

| Rationalization | Reality |
|---|---|
| "We'll fix a11y later" | Violations compound as more UI builds on the inaccessible base, and remediation gets more expensive, not cheaper. |
| "The automated scan came back clean" | Automated tools can't verify keyboard operability or screen-reader comprehension. Clean scan + no manual pass = unverified, not accessible. |
| "It's an internal tool" | Internal tools are used by employees and contractors who may need assistive tech, and in many jurisdictions internal tools fall under the same regulations as public ones. |
| "I'll just add `aria-label` everywhere" | ARIA overrides the accessible name; wrong or redundant labels make things worse than no ARIA at all. Fix the semantics first. |
| "The design system is accessible, so my usage is" | A design system provides accessible primitives. Composing them wrong (missing label association, broken heading order) still breaks accessibility. |

## Red flags

- Clickable-looking elements that can't receive keyboard focus
- Color as the only signal for state (red border alone for "invalid")
- Focus outline removed (`outline: none`) with no visible replacement
- A modal that doesn't trap focus while open or restore it on close
- Heading levels skipped (`h2` straight to `h4`) for visual sizing reasons

## Verification

- [ ] No Critical or Serious findings remain from the automated pass
- [ ] Full keyboard walkthrough completed (tab order, activation, escape, no traps)
- [ ] Screen reader walkthrough completed by heading, landmark, and link
- [ ] Contrast ratios verified for text and UI components
- [ ] Page usable at 200% zoom with no content loss
