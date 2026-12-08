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

Document approved architectural changes and significant trade-offs in `.worklog/README.md`, the single source of truth for decisions.

---

# Architecture Proposal (DRAFT — pending review)

> **Status: PROPOSAL.** Nothing below is approved or implemented. Sections 1–7 above are unchanged.
> Per AGENTS.md §11 no application code is written until this is approved. Once a proposal item is approved it is recorded in `.worklog/README.md` as a numbered decision (D1, D2, …) and this section is updated to reference it. The list of decisions waiting for approval is in P12.

## P1. What `skills.json` actually contains (inspected, not assumed)

| Fact | Value |
|---|---|
| Records | 100, unique `id`s (non-contiguous, e.g. 1, 4, 1628), unique names |
| Fields | only `id`, `name`, `parent_id` |
| Shape | a **forest**: 40 roots (`parent_id: null`), 60 children, max depth 2 (3 levels) |
| Integrity | no dangling `parent_id`, no cycles |
| Missing entirely | prerequisites, descriptions, categories vs. skills, goal/role requirements, required levels, resources, effort estimates |

Consequences:

1. **The only relationship available is `parent_id`.** AGENTS.md §7 forbids inventing prerequisites, so the proposal treats `parent_id` as the single dependency edge ("learn the parent before the child"). It is a taxonomy edge, not a curated learning prerequisite, and some edges are debatable: Next.js → Node.js (not React), Kotlin → Android, Jest/Cypress → JavaScript, Firebase → Mobile, Bash → DevOps, Angular → TypeScript. We follow the data as given and do not "fix" it.
2. **Roots mix categories and concrete skills** ("Mobile", "Design", "AI", "API", "SQL" vs. "Redis", "Git"). The data does not distinguish them, so every node is a skill that can be rated.
3. **Goal requirements do not exist in the data** (see P5). This is the largest gap between the spec and the available data.
4. The edge model must still be a general DAG (Kahn's algorithm, cycle check on import), so a curated prerequisite overlay can be added later without redesign.
5. Taxonomy gaps are real (e.g. no Elixir, Rust, Ruby, HTTP). Users can only pick from the taxonomy; custom skills are out of scope because they would have no dependency data.

## P2. Domain boundaries (proposed)

The current candidates (Accounts, Skills, Learning, Agents) would leave `Learning` owning profile, goals, gaps, roadmaps and progress. Proposed split:

| Context | Owns | DB access |
|---|---|---|
| `Accounts` | users, sessions/tokens (generated auth) | yes |
| `Skills` | read-only taxonomy, import, in-memory graph | yes (import/read) |
| `Profiles` | a user's skills: level 0–4, experience notes | yes |
| `Goals` | goals, required skills + levels + reasons, templates | yes |
| `Analysis` | **pure** engine: graph ops, gap analysis, roadmap planning, effort | **no Repo, no Ecto queries** |
| `Learning` | roadmaps, steps, progress, reconciliation on recalculation; calls `Analysis` | yes |
| `Assistant` (renamed from `Agents`, to avoid confusion with coding-agent files) | AI provider, context builder, validation, fallback, conversations | yes |

Rules: LiveViews call only context public APIs; contexts never reach into each other's tables (call the other context); `Analysis` depends on nothing but plain data structures, so it is deterministic and testable without a database or LLM (AGENTS.md §7).

## P3. Module structure (proposed)

```
lib/skillpath_ai/
  accounts/ ...                      # phx.gen.auth output (scope-aware)
  skills.ex                          # context API
  skills/{skill.ex, importer.ex, graph_cache.ex}
  profiles.ex, profiles/user_skill.ex
  goals.ex, goals/{goal.ex, goal_skill.ex, templates.ex}
  analysis/
    graph.ex                         # struct built from taxonomy; ancestors/topsort/validate
    gap.ex                           # requirements + profile -> gap report
    roadmap_planner.ex               # gap report -> ordered steps
    effort.ex                        # level-delta -> hours (config)
  learning.ex, learning/{roadmap.ex, roadmap_step.ex, reconciler.ex}
  assistant.ex
  assistant/{provider.ex (behaviour), providers/openai.ex, context_builder.ex,
             response_schema.ex, fallback.ex, rate_limiter.ex}
lib/skillpath_ai_web/live/{dashboard,skills,goals,gap,roadmap,progress,assistant}_live.ex
```

## P4. Database schema (proposed)

Conventions: user-owned tables use `binary_id` PKs (defence in depth against enumeration; authorization is still enforced by scoped queries); taxonomy keeps its source integer id. CHECK constraints for levels; FKs `on_delete` explicit; user-owned tables carry `user_id` directly so isolation is a single `WHERE`; child rows (`goal_skills`) are reachable only through a goal that was fetched with that filter.

| Table | Key columns | Constraints / indexes |
|---|---|---|
| `users`, `users_tokens` | generator defaults | unique citext email |
| `skills` | `id` (= skills.json id), `name`, `parent_id` FK→skills, `depth` | unique name; index `parent_id`; imported idempotently |
| `user_skills` | `user_id`, `skill_id`, `level` 0–4, `years_experience`, `notes` | unique (`user_id`,`skill_id`); CHECK level 0..4 |
| `goals` | `user_id`, `title`, `kind` (role/project/stack/specialization), `description`, `status`, `template_key` | index (`user_id`,`status`) |
| `goal_skills` | `goal_id`, `skill_id`, `required_level` 1–4, `reason`, `origin` (template/user) | unique (`goal_id`,`skill_id`) |
| `roadmaps` | `user_id`, `goal_id`, `generated_at`, `inputs_hash` | unique (`goal_id`): one live roadmap per goal, reconciled in place; `inputs_hash` lets an unchanged plan skip all writes |
| `roadmap_steps` | `roadmap_id`, `user_id`, `skill_id`, `position`, `from_level`, `target_level`, `kind` (required/prerequisite), `reason`, `needed_by` (skill ids), `effort_hours`, `status` (pending/completed/archived), `completed_level`, `completed_at` | unique (`roadmap_id`,`skill_id`); index (`roadmap_id`,`position`); `completed_level` is what survives recalculation |
| `conversations` | `user_id`, `goal_id` | unique (`goal_id`): one conversation per goal; deleted with the goal |
| `messages` | `conversation_id`, `user_id`, `role` (user/assistant), `content`, `source` (ai/fallback), microsecond `inserted_at` | index (`conversation_id`, `inserted_at`); trimmed to the newest 200 per conversation |

Notes: absent `user_skills` row ≡ level 0. Prerequisite reasons are derived, not free text, so they cannot contradict the graph. Pagination is needed only for messages and (later) history; taxonomy and per-user lists are small.

## P5. Open data problems and proposed answers

| Spec need | Not in `skills.json` | Proposal (needs approval) |
|---|---|---|
| Goal requirements + levels | no roles/stacks, no levels | (a) users build a goal by picking taxonomy skills + levels (always available); (b) a small set of **curated goal templates** (implemented in `Goals.Templates`, resolved against `skills.json` at compile time so an unknown skill fails the build); (c) optional AI "suggest requirements", constrained to existing skill ids, shown to the user for confirmation and never saved automatically |
| Step description | none | deterministic: hierarchy path + level change (e.g. "JavaScript › Node.js › Next.js: 1 → 3"); AI may add an optional, cached, clearly-labelled blurb |
| Recommended resources | none | MVP: deterministic search/docs links per skill name; AI may suggest resource *titles* (labelled AI-suggested, no URLs trusted). A curated resource file is a later content task |
| Effort estimate | none | deterministic formula from level delta using tunable constants (placeholder, e.g. hours per level step), shown as "estimate". These numbers are our heuristic, not data, and will be documented as such |

## P6. Algorithms (proposed)

**Graph (`Analysis.Graph`).** Built once from the `skills` table (or JSON at import time) into an immutable struct, cached via `:persistent_term` and rebuilt on import. Validates unique ids, no dangling parents, acyclicity (Kahn). Operations: `ancestors/2` (walk parent chain, O(depth)), `descendants/2`, `topological_order/1`. Order is deterministic: ties broken by (depth, name, id).

**Gap analysis (`Analysis.Gap`)** — pure function of `(graph, requirements, profile, opts)`:
1. `current(s) = profile[s] || 0`. For each explicit requirement `gap = max(0, required − current)`; status = `satisfied | insufficient | missing`.
2. **Prerequisite expansion:** for every explicit requirement that still has a gap, add each ancestor as an implied requirement at `prereq_min_level` (default 1, a module constant) unless an explicit requirement is higher; record `needed_by`.
3. **Demonstrated competence rule:** if the dependent skill is already satisfied, its ancestors are *not* flagged (someone rated Advanced in Next.js who never rated Node.js is not told to learn Node.js).
4. Output is a sorted, deterministic report: gaps, satisfied items, totals. No LLM input anywhere.

**Roadmap (`Analysis.RoadmapPlanner`).** Take gap skills, order by the global topological order of the graph (a parent always precedes its child even when an intermediate ancestor is already satisfied), tie-break by explicit-before-implied, then name. One step per skill, raising `from_level → target_level`. "Next recommended step" = first pending step whose in-plan ancestors are all completed.

**Reconciliation on recalculation (`Learning.Reconciler`)**, in one transaction: recompute plan; for each existing step matched by `skill_id`: keep `completed` if completed `target_level ≥` new target; reopen as pending (visible note) if the target rose; delete pending steps no longer needed; retain completed steps no longer needed as archived history. Satisfies "preserve completed progress where still relevant".

Complexity is trivial at this scale (100 nodes), so there are no caching or optimisation needs beyond the graph cache. Property-based tests will cover: output respects the topological constraint, results are independent of input ordering, gap ≥ 0, idempotence, reconciliation never loses a still-relevant completion.

## P7. Authentication and authorization (proposed)

- Use the generator-provided auth (`mix phx.gen.auth`) of the selected Phoenix version, including its secure password hashing and session handling; confirm the exact flow (magic link vs. password) at M2.
- Use the scope pattern (current Phoenix generators): every context function takes `%Scope{user: user}`; every query filters on `scope.user.id`; client-supplied ids are only lookup keys inside that filter. Foreign or unknown ids return `{:error, :not_found}`, never 403 vs 404 distinctions that leak existence.
- Tests for each context assert cross-user isolation.
- Rate limit login, signup and assistant endpoints (see P8).

## P8. AI integration (proposed)

- **Boundary:** `Assistant.Provider` behaviour (`complete/2`) with one adapter built on `Req`. Provider choice is open (P12); OpenAI Chat Completions is the current adapter (D17). Key from runtime env only (`config/runtime.exs`).
- **Resilience:** explicit connect/receive timeouts, at most 2 retries with backoff on 429/5xx/timeouts, a hard per-request token cap, per-user rate and daily limits, simple circuit breaker after consecutive failures.
- **Context minimisation:** `ContextBuilder` whitelists fields: skill names and levels, goal title, gap/roadmap summary, recent messages. No email, name or internal ids go to the provider.
- **Structured output:** request JSON, validate with an Ecto embedded schema; any skill reference must resolve to an existing taxonomy node; reject and fall back otherwise. AI output is rendered as escaped text only. It never writes to the database, edits requirements, or changes dependency/level calculations; every mutation is a user-confirmed action through normal contexts.
- **Prompt injection:** user text and goal descriptions are untrusted data in the prompt; the system prompt is fixed; the model has no tools that mutate state.
- **Fallback:** `Assistant.Fallback` produces deterministic answers (explain gap, next step, why a skill matters via its hierarchy path and `needed_by`) from the engine. Used on any failure, and labelled `source: fallback` in the UI. Built **before** the real provider.
- **Async:** LiveView `start_async` with a supervised task; no streaming in MVP. Provider tests use `Req.Test` stubs, so CI never calls the network.

### P8 as built

Implemented in `SkillpathAi.Assistant.*`: `Context` (whitelisted data only: no ids, email, goal description or profile notes), `Fallback` (deterministic), `Provider` behaviour with a `Providers.OpenAI` adapter on `Req`, `Prompt` (fixed system prompt, data passed as one escaped JSON block), `Response` (strict validation), `Guard` (per-user rate limits and circuit breaker). Known limits:

- The model's `next_skill` is validated against the graph, but skill names mentioned in free-form answer text are not. The UI therefore labels AI output as advisory and the roadmap order always comes from the engine.
- `Guard` state is per node (ETS), so behind a load balancer the effective limits multiply by the number of nodes.
- Provider calls run in a LiveView `start_async` task; there is no streaming.

## P9. Background processing, deployment, scaling (proposed)

- **No job queue in the MVP.** Gap/roadmap recalculation is in-memory and takes milliseconds; AI calls run as supervised async tasks. Revisit Oban (Postgres-backed) only if we add emailing, batch regeneration or long AI work. Avoids an extra dependency now.
- Taxonomy and graph are immutable per release, so multiple nodes need no coordination. ETS rate limiting is per node and therefore approximate behind a load balancer; acceptable initially, move to the database/shared store if abuse becomes a concern.
- Deployment: Phoenix release in a container, all secrets via env, `force_ssl`/HSTS and secure cookies in prod, `SECRET_KEY_BASE`, pool size from env. Target platform not chosen (P12).

## P10. Risks

| Area | Risk | Mitigation |
|---|---|---|
| Data | thin taxonomy data leads to weak roadmaps; debatable parent edges | state the limits in UI copy; overlay mechanism later; never silently edit data |
| Security | IDOR across user-owned rows | scope pattern + `user_id` on every table + isolation tests |
| Security | XSS via AI/user text, prompt injection | escaped rendering, fixed system prompt, no mutating tools |
| Security | secret leakage in logs/errors | env-only config, filter parameters, generic error messages, `sobelow` (dev only) |
| Cost/abuse | AI endpoint spam | per-user limits, token caps, daily budget |
| Reliability | provider outage or malformed output | timeouts, retries, validation, deterministic fallback |
| Correctness | reconciliation losing progress | transaction + property tests |
| Performance | N+1 when rendering roadmaps/profiles | preload/joins in context queries; indexes above; graph in memory |
| Process | worklog/commit-trailer drift | log decisions before the first implementing commit; verify links each milestone |

## P11. Implementation milestones (proposed; each ends with a report of changed files, tests run, open issues)

| # | Milestone | Outcome |
|---|---|---|
| M0 | Environment + approval | Elixir/Erlang installed (currently **not installed** locally), review of this document, decisions logged |
| M1 | Foundation | `mix phx.new` (Postgres, LiveView, Tailwind/DaisyUI), runtime config, CI-style checks: `format --check-formatted`, `compile --warnings-as-errors`, `test` |
| M2 | Accounts | generated auth, scope plumbing, app shell/layout with navigation |
| M3 | Skills + Graph | importer (idempotent, validated), `Analysis.Graph`, data-integrity and property tests |
| M4 | My Skills | profile CRUD LiveView, isolation tests |
| M5 | Goals | goal CRUD, requirements, templates, "add/remove required skill" |
| M6 | Gap analysis | `Analysis.Gap`, gap screen with reasons |
| M7 | Roadmap + progress | planner, reconciler, completion, next step, dashboard |
| M8 | Assistant | fallback first, then provider adapter, rate limiting, conversations |
| M9 | Hardening + release | a11y pass, empty/loading/error states, security headers, release build, docs, worklog link verification |

Engine milestones (M3, M6, M7) land their pure modules and tests before the UI that uses them.

## P12. Decisions

**Approved (review answers) and logged in `.worklog/README.md`:**

- **D1** Goals: custom goals plus a small curated template set (common engineering roles, taxonomy ids only); AI-generated goals require user confirmation.
- **D2** `prereq_min_level` = 1 (Beginner).
- **D3** Completing a step never changes proficiency automatically; the user is asked first.
- **D4** Multiple active goals, each with its own roadmap and progress (matches the P4 schema; roadmap is per goal).
- **D5** Default model `gpt-4o-mini` (changed from `claude-sonnet-5-5` by D17); provider and model configurable via runtime config.
- **D6** Placeholder effort estimates (clearly labelled) and deterministic resource search links for the MVP.
- **D7** `.worklog/README.md` is the single source of truth; `DECISIONS.md` references removed.

**Also approved and logged:**

- **D8** Modular monolith with the P2 context split (`Assistant` rename; pure `Analysis`).
- **D9** `parent_id` is the sole prerequisite edge; DAG-capable engine.
- **D10** Demonstrated-competence rule (P6, step 3).
- **D11** One live roadmap per goal, reconciled in place.
- **D12** No job queue in the MVP.
- **D13** Fallback-first assistant build order.

Consequence of D3 for P6: reconciliation compares plans against the *profile as the user left it*; completed steps are tracked separately from proficiency, and finishing a step triggers a confirmation prompt ("update My Skills to level N?").

## P13. Documentation inconsistencies to resolve

- **Resolved:** all `DECISIONS.md` references were removed; `.worklog/README.md` is the single source of truth.
- `.worklog/README.md` keeps its existing template by instruction (blank "About your build", the example block, wording about "five days"). Approved decisions are added above the example; the example is deleted before submission.
- `STACK_TIERS.md` is not referenced by the product spec or AGENTS.md. It is treated as background context, not as a product input, unless you say otherwise.