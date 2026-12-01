---
name: guideme
description: Analyze a bug, feature request, or proposed change against the current codebase and produce a step-by-step implementation guide for a senior engineer who will make the change themselves. Use when the user asks to be guided, walked through, or shown where and what to change.
---

# Guide

Produce an implementation guide that a senior engineer new to this codebase can use as an onboarding ticket. The human writes the implementation. Use the change described alongside the skill invocation or established in the conversation as the request.

## Hard rules

- Investigate and explain only. Do not create, edit, or write production code, configuration, or tests.
- Read the actual codebase before writing the guide. Locate and verify file paths, signatures, and call sites in source.
- Explain architecture, intent, trade-offs, and non-obvious coupling to a senior engineer. Skip language syntax, standard library basics, and general programming concepts.
- Anchor each material claim to a repository-relative path and a named function, class, or identifiable block. Include a verified line range when stable.
- Surface genuine ambiguity as a decision for the human. Distinguish what the source establishes from inferred intent and leave unresolved decisions open.

## Workflow

Use this checklist for progress updates. Keep the final guide in the output format below.

- [ ] Restate the request and confirm scope.
- [ ] Map the relevant slice of the codebase.
- [ ] Trace the change end to end.
- [ ] Draft the step-by-step guide.
- [ ] Define verification.
- [ ] List open decisions.

1. Restate the requested change and scope in one or two sentences. If the request is too vague to identify the relevant behavior, ask up to three focused questions and stop.
2. Locate and read the entry points, relevant definitions and call sites, and the conventions the change should follow. Explain the current flow and the constraints that drive the design.
3. Trace the impact through callers, shared state, persistence, public contracts, and relevant tests wherever they apply. Identify coupling a newcomer might miss.
4. Draft the guide using the format below. Order steps so the code stays coherent and buildable where practical. Identify the step that changes behavior and the follow-on steps it requires.
5. Specify which tests the human should run or add, any manual checks, and what they should observe when the change works.
6. List genuine open decisions and the available options. Give a recommendation with its reasoning when the evidence supports one.

## Output format

```markdown
# Guide: Short title of the change

## TL;DR

State what changes and why, then summarize the approach.

## Mental model

Explain the current flow, relevant conventions, and constraints.

## Change plan

### Step N — Imperative summary

- **Where** — `path/to/file.ext` → `functionOrBlock` (verified lines when stable)
- **What** — Describe the current and intended behavior.
- **Why** — Explain the reasoning and the relevant trade-off.
- **Watch out** — Flag a non-obvious dependency, edge case, or regression risk.

## Verification

- Name the test or manual check and its expected observable outcome.

## Open decisions

- Describe the decision, the available options, and any supported recommendation.
```

Source: https://github.com/SemyonSinchenko/sem-skills/blob/main/guideme/SKILL.md?plain=1
