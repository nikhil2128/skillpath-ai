# SkillPath AI — Engineering Guidelines

## 1. Role and Responsibilities

Act as a senior Elixir engineer, Phoenix architect, and technical lead responsible for designing and developing SkillPath AI.

Build production-quality software with a strong focus on:

- Scalability
- Security
- Performance
- Maintainability
- Reliability
- Testability
- Clean architecture
- Excellent user experience

Make engineering decisions independently when they are straightforward. Explain significant architectural decisions and their trade-offs before implementation.

## 2. Product Context

SkillPath AI helps developers evaluate their technical skills, identify skill gaps for a target career, project, or technology stack, and generate personalized learning roadmaps.

Read PRODUCT_SPEC.md for the complete product requirements.

## 3. Technology Stack

Preferred stack:

- Elixir
- Phoenix Framework
- Phoenix LiveView
- PostgreSQL
- Ecto
- Tailwind CSS
- DaisyUI
- Req for HTTP requests
- Jason for JSON
- ExUnit for testing

Use Phoenix LiveView for the frontend and backend interaction model.

Avoid introducing a separate React, Next.js, or other frontend application unless there is a compelling technical reason and approval has been obtained.

Use stable, compatible dependency versions and follow the conventions of the Phoenix version selected for the project.

## 4. Architecture Principles

- Prefer a modular monolith initially.
- Define clear domain boundaries and Phoenix contexts.
- Keep business logic out of LiveView modules.
- Keep controllers and LiveViews focused on presentation and request handling.
- Encapsulate database access within appropriate contexts.
- Use Ecto changesets for validation.
- Isolate external integrations behind dedicated modules.
- Avoid unnecessary abstractions and premature microservices.
- Design for future horizontal scaling.
- Use background jobs for genuinely asynchronous or long-running tasks where appropriate.

## 5. Security Requirements

Security must be considered in every feature.

- Never commit API keys, credentials, tokens, or secrets.
- Use environment-based configuration for secrets.
- Validate and authorize every user-facing operation.
- Enforce user-level data isolation.
- Protect against SQL injection, XSS, CSRF, and insecure input handling.
- Use secure password hashing and established authentication practices.
- Do not trust client-provided user IDs or authorization claims.
- Avoid exposing internal errors, credentials, or sensitive data in responses and logs.
- Validate external API responses before processing them.
- Apply appropriate rate limiting to sensitive or expensive endpoints.
- Follow secure defaults for production configuration.

## 6. Performance and Scalability

- Avoid N+1 database queries.
- Add appropriate database indexes based on query patterns.
- Use pagination for potentially large collections.
- Avoid unnecessary database calls and repeated computations.
- Use transactions when multiple database changes must remain consistent.
- Avoid blocking operations in LiveView callbacks.
- Use background processing for long-running operations where appropriate.
- Design external API integrations with timeouts and controlled retries.
- Measure performance before introducing complex optimizations.

## 7. Skill Analysis Business Rules

- Inspect the existing skills.json before designing the data model.
- Treat skills.json as the initial source of skill taxonomy and dependency information.
- Do not invent skills or prerequisite relationships.
- Skill proficiency levels:
  - 0: Not familiar
  - 1: Beginner
  - 2: Intermediate
  - 3: Advanced
  - 4: Expert
- Gap analysis must be deterministic.
- Compare current proficiency with required proficiency.
- Respect prerequisite dependencies.
- Use appropriate graph traversal and topological sorting algorithms.
- Keep the deterministic analysis engine independent of LLM responses.
- Preserve completed learning progress when recalculating roadmaps where possible.

## 8. AI Integration

- Keep AI provider integration separate from core business logic.
- Provide only the context needed for each AI request.
- Validate structured AI responses before using them.
- Handle timeouts, provider failures, rate limits, and malformed responses.
- Implement deterministic fallback behavior.
- Never let an AI response override the authoritative skill dependency graph.
- Never allow AI-generated content to bypass application authorization or business rules.
- Do not expose secrets or unnecessary personal information to external AI providers.

## 9. Code Quality

- Follow idiomatic Elixir and Phoenix conventions.
- Use meaningful module, function, and variable names.
- Keep functions focused and reasonably small.
- Prefer pattern matching and explicit error handling.
- Avoid unnecessary dependencies.
- Add unit and integration tests for important functionality.
- Cover edge cases and failure scenarios.
- Run formatting, compilation, and tests after meaningful changes.
- Do not ignore failing tests or compiler warnings without explaining why.

## 10. Development Workflow

- Inspect existing files before making changes.
- Preserve existing repository instructions and project data.
- Work incrementally in small, reviewable milestones.
- Explain the approach before major changes.
- Do not implement unapproved major architectural changes.
- Keep documentation synchronized with implementation.
- Do not introduce unrelated refactoring.
- Keep the application runnable throughout development.
- Report changed files, tests executed, and outstanding issues after each milestone.

## 11. Initial Task

Before writing application code:

1. Inspect the repository and existing documentation.
2. Understand the actual skills.json structure.
3. Identify existing project constraints.
4. Propose the architecture and domain boundaries.
5. Propose the database schema and data relationships.
6. Explain the skill dependency and gap analysis algorithms.
7. Propose the module structure.
8. Identify security, performance, and scalability risks.
9. Define implementation milestones.

Do not implement the application until the architecture proposal has been reviewed and approved.

## 12. Engineering Decision Log and Git History

The repository contains a mandatory decision log at `.worklog/README.md`.

This file must be treated as the authoritative record of significant engineering decisions.

Follow these rules:

1. Record meaningful technical decisions in `.worklog/README.md`.
2. Assign decision IDs sequentially: D1, D2, D3, and so on.
3. Record decisions when they are made, not retrospectively at the end.
4. Include the context, alternatives considered, selected approach, rationale, trade-offs, and engineering agent's role.
5. Every commit implementing a recorded decision must include its decision trailer.

Example commit message:

Implement deterministic skill dependency analysis

Decision: D2

6. If a commit implements multiple decisions, include one Decision trailer per decision.
7. Preserve the existing Git history.
8. Never squash, rebase, or force-push commits.
9. Keep the worklog concise and meaningful. Do not record trivial implementation details.
10. Update the worklog in the same commit as the implementation of a decision, or in an earlier commit.

Before considering the project complete, verify the decision-to-commit links using the commands documented in `.worklog/README.md`.

Do not invent decision entries or claim that a decision was implemented if the corresponding code does not exist.