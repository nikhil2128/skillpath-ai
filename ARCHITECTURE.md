# SkillPath AI — Architecture

## 1. Architectural Direction

Build SkillPath AI as a modular monolith using Elixir and Phoenix LiveView.

The initial application should be simple to develop and deploy while allowing future growth.

## 2. Preferred Technologies

- Elixir
- Phoenix
- Phoenix LiveView
- PostgreSQL
- Ecto
- Tailwind CSS
- DaisyUI
- Req
- Jason
- ExUnit

## 3. Proposed Domain Boundaries

Initial candidates:

- Accounts
- Skills
- Learning
- Agents

These are proposed boundaries, not finalized implementation decisions.

## 4. Architecture Principles

- Separate presentation from business logic.
- Keep business logic in Phoenix contexts and domain modules.
- Keep skill analysis deterministic.
- Isolate AI integrations.
- Use database transactions for operations requiring consistency.
- Apply authentication and authorization consistently.
- Design for horizontal scalability.
- Avoid unnecessary distributed infrastructure.

## 5. Skill Dependency Engine

The existing skills.json must be inspected before designing the dependency model.

The engine should support:

- Skill lookup.
- Dependency traversal.
- Proficiency comparison.
- Gap calculation.
- Prerequisite validation.
- Topological ordering for learning paths.

## 6. Technical Design

The following must be established after repository inspection:

- Phoenix context boundaries.
- Database entities and relationships.
- Module structure.
- Skill import strategy.
- Dependency graph representation.
- Learning path generation strategy.
- Authentication and authorization model.
- AI provider integration.
- Background processing requirements.
- Deployment architecture.

## 7. Architecture Evolution

Document approved architectural changes and significant trade-offs in DECISIONS.md.