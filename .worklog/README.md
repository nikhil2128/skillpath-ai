# Work log

Record the decisions that shaped your solution, and why you made them. Pick real choices you had to weigh, not every small step. Judges and reviewers read this alongside your code, demo and agent files.

Keep it short: a few lines per field is enough. Don't put your name or other personal details in this file.

## Linking decisions to your git history

Every decision must be traceable in your commits. Follow these three rules:

1. **Give each decision an ID**: `D1`, `D2`, `D3`, and so on, in the order you make them.
2. **Log it when you make it.** Add the entry to this file in the same commit as the first code that carries the decision out, or in an earlier commit. Don't write the log at the end.
3. **Tag every commit that carries the decision out** with a trailer on the last line of the commit message:

   ```
   Add retry wrapper for outbound HTTP calls

   Decision: D4
   ```

   A commit that carries out more than one decision gets one trailer line per decision.

Don't squash, rebase or force-push your history, because that removes the link between this log and your code.

Check your links before you submit:

```
git log --grep="Decision: D4" --oneline
git log --oneline -- .worklog/README.md
```

The first command should list the commits for that decision. The second should show this file growing over the five days, not appearing in one commit at the end.

## About your build

| | |
|---|---|
| Stack you built in | |
| Interface (API, CLI, UI, other) | |
| Coding agent(s) and model(s) | |
| LLM used in the agent feature | |
| Extensions built, if any | |

## Decisions

Copy the block below once per decision.

### D1. Title of the decision

- **When:** day 1, 2, 3, 4 or 5
- **Area:** for example architecture, data, testing, tooling, interface, agent setup
- **Context:** what problem or question you faced
- **Options considered:** the alternatives you weighed, at least two
- **Choice:** what you went with
- **Why:** the reasons, including trade-offs you accepted
- **Agent's role:** what you asked your coding agent to do here, and where you steered, corrected or overruled it
- **Commits:** short hashes of the commits tagged `Decision: D1`, filled in as you go
- **Looking back:** would you decide the same way? What would you change with more time?

### D1. Goal data: custom goals plus curated templates

- **When:** day 1
- **Area:** data
- **Context:** `skills.json` has no role, stack or required-level data, but the spec needs goals with skill requirements.
- **Options considered:** user-built goals only; curated templates only; AI-generated requirements; custom goals plus templates.
- **Choice:** custom goals plus a small curated set of common engineering-role templates that reference only `skills.json` ids (enforced by a test). AI-suggested goals are drafts the user must confirm.
- **Why:** gives a usable start without inventing taxonomy data, and keeps AI from writing data on its own. Trade-off: templates are hand-authored content that needs upkeep.
- **Agent's role:** inspected the data, found the gap, proposed the options; the decision was made by the user.
- **Commits:** `df2e40a`
- **Looking back:** to be filled in.

### D2. Prerequisite threshold is Beginner (level 1)

- **When:** day 1
- **Area:** business rules
- **Context:** an implied prerequisite needs a minimum level to count as satisfied.
- **Options considered:** level 1 (Beginner); level 2 (Intermediate).
- **Choice:** level 1, held in one configurable constant.
- **Why:** avoids bloating roadmaps with prerequisites the user only needs to understand at a basic level. Trade-off: some dependents may be started with shallow groundwork.
- **Agent's role:** proposed default 1 and flagged it as open; user confirmed.
- **Commits:** `2488ea7`
- **Looking back:** to be filled in.

### D3. Completing a step never changes proficiency automatically

- **When:** day 1
- **Area:** product behaviour
- **Context:** whether finishing a learning step should raise the skill level in the user's profile.
- **Options considered:** automatic update; ask the user first; never update.
- **Choice:** ask the user before changing their profile.
- **Why:** proficiency is the user's own assessment and drives the deterministic analysis, so it should only change by their choice. Trade-off: one extra prompt per completed step.
- **Agent's role:** raised the question; user decided.
- **Commits:** `98957bc`
- **Looking back:** to be filled in.

### D4. Multiple active goals, each with its own roadmap and progress

- **When:** day 1
- **Area:** data, product behaviour
- **Context:** whether a user can pursue more than one goal at once.
- **Options considered:** one active goal; several active goals.
- **Choice:** several, with a separate roadmap and progress per goal.
- **Why:** matches how developers plan; the schema is keyed by goal so it costs little. Trade-off: the same skill can appear in several roadmaps, so completion semantics must be handled per goal.
- **Agent's role:** designed the schema to allow either; user chose.
- **Commits:** `df2e40a` (schema and screens), `98957bc` (per-goal roadmaps and progress)
- **Looking back:** to be filled in.

### D5. Default AI model is claude-sonnet-5-5, configurable

- **When:** day 1
- **Area:** agent setup
- **Context:** the assistant needs an LLM provider and model.
- **Options considered:** a smaller, cheaper model; Claude Sonnet 5.5; hard-coding a provider.
- **Choice:** `claude-sonnet-5-5` as the default, with provider and model set through runtime configuration. Deterministic fallback remains for provider failures.
- **Why:** quality for explanations while staying swappable. Trade-off: higher cost per request, mitigated by rate limits and token caps.
- **Agent's role:** suggested a Claude model; user picked the specific model.
- **Commits:** `80bba9d`
- **Looking back:** to be filled in.

### D6. Placeholder effort estimates and deterministic resource links

- **When:** day 1
- **Area:** product content
- **Context:** the data has no effort or resource information.
- **Options considered:** AI-generated estimates and URLs; a curated resource file; deterministic formula and search links.
- **Choice:** a tunable formula based on level change, clearly labelled as an estimate, plus deterministic search links per skill name.
- **Why:** no hallucinated URLs or false precision, and no content-authoring work in the MVP. Trade-off: generic resources.
- **Agent's role:** proposed the options; user accepted.
- **Commits:** `98957bc`
- **Looking back:** to be filled in.

### D7. The worklog is the single source of truth for decisions

- **When:** day 1
- **Area:** tooling, documentation
- **Context:** README and ARCHITECTURE referenced a `DECISIONS.md` that does not exist, conflicting with AGENTS.md.
- **Options considered:** create a pointer `DECISIONS.md`; remove the references.
- **Choice:** removed all `DECISIONS.md` references; `.worklog/README.md` keeps its existing template.
- **Why:** one log avoids drift.
- **Agent's role:** found the inconsistency; edited README.md and ARCHITECTURE.md as instructed.
- **Commits:** `d14832a`
- **Looking back:** to be filled in.

### D8. Modular monolith with a pure Analysis engine

- **When:** day 1
- **Area:** architecture
- **Context:** the initial four contexts (Accounts, Skills, Learning, Agents) would leave Learning owning profile, goals, gaps, roadmaps and progress.
- **Options considered:** the original four contexts; a split into Accounts, Skills, Profiles, Goals, Learning, Assistant plus a database-free Analysis module; microservices.
- **Choice:** the split of seven modules in ARCHITECTURE.md P2. `Agents` is renamed `Assistant`. `Analysis` takes plain data and never touches the database or an LLM.
- **Why:** clear boundaries, and the deterministic engine is testable alone. Trade-off: more modules up front.
- **Agent's role:** proposed the split; user approved.
- **Commits:** `99044fd` (Phoenix foundation; decision recorded in `d14832a`)
- **Looking back:** to be filled in.

### D9. `parent_id` is the only prerequisite edge

- **When:** day 1
- **Area:** data, business rules
- **Context:** `skills.json` has only `id`, `name`, `parent_id`; AGENTS.md forbids inventing prerequisites.
- **Options considered:** use `parent_id` as given; add a hand-curated prerequisite overlay; let AI propose edges.
- **Choice:** use `parent_id` unchanged. The engine handles a general DAG with a cycle check, so an overlay can be added later with approval.
- **Why:** it is the only authoritative data. Trade-off: some edges are debatable (e.g. Next.js under Node.js) and we do not correct them.
- **Agent's role:** inspected the data and listed the debatable edges; user approved.
- **Commits:** `ddca080`
- **Looking back:** to be filled in.

### D10. Demonstrated-competence rule for implied prerequisites

- **When:** day 1
- **Area:** business rules
- **Context:** a user may be strong in a skill but never have rated its parent.
- **Options considered:** always flag every ancestor of a required skill; flag ancestors only while the dependent skill still has a gap.
- **Choice:** ancestors are flagged only while the dependent skill has a gap.
- **Why:** avoids telling an Advanced Next.js user to learn Node.js. Trade-off: a missing parent is not reported once the child is satisfied.
- **Agent's role:** proposed the rule; user approved.
- **Commits:** `2488ea7`
- **Looking back:** to be filled in.

### D11. One live roadmap per goal, reconciled in place

- **When:** day 1
- **Area:** data
- **Context:** the spec requires completed progress to survive recalculation.
- **Options considered:** a new versioned roadmap per recalculation; one roadmap per goal updated in a transaction.
- **Choice:** one roadmap per goal, updated in a transaction. Completed steps are kept if still relevant, reopened if the target level rose, and archived if no longer needed.
- **Why:** simpler queries and no version bookkeeping. Trade-off: no full roadmap history.
- **Agent's role:** proposed; user approved.
- **Commits:** `98957bc`
- **Looking back:** to be filled in.

### D12. No background job queue in the MVP

- **When:** day 1
- **Area:** architecture
- **Context:** the stack guidelines favour background jobs only where genuinely needed.
- **Options considered:** add Oban now; supervised async tasks only.
- **Choice:** supervised async tasks. Recalculation runs in milliseconds in memory and AI calls run as async tasks.
- **Why:** one less dependency and moving part. Trade-off: no durable retries, so revisit if we add email or batch work.
- **Agent's role:** proposed; user approved.
- **Commits:** none yet
- **Looking back:** to be filled in.

### D13. Build the deterministic assistant fallback before the AI provider

- **When:** day 1
- **Area:** agent setup
- **Context:** the spec requires graceful behaviour when the AI provider is unavailable.
- **Options considered:** provider first, fallback later; fallback first.
- **Choice:** fallback first, then the provider adapter.
- **Why:** the app is fully useful without AI, and failure handling cannot be forgotten. Trade-off: the AI feature arrives later.
- **Agent's role:** proposed; user approved.
- **Commits:** `80bba9d`
- **Looking back:** to be filled in.

### D14. Authentication: magic link plus optional password, via the Phoenix generator

- **When:** day 1
- **Area:** security
- **Context:** the product needs secure authentication; AGENTS.md requires established practices and secure password hashing.
- **Options considered:** magic link only; magic link plus password; password only; a hand-rolled or third-party auth library.
- **Choice:** the generator-provided `mix phx.gen.auth` (LiveView, UUID primary keys, bcrypt hashing, scope pattern). Accounts are created by email and confirmed by magic link; a user can then set a password from settings. Password is never accepted at registration.
- **Why:** avoids the credential pre-stuffing attack the generator docs describe (an attacker pre-registering a victim's email with a password), reuses reviewed code, and works in dev without an email provider. Trade-off: production needs a real mail provider for magic links.
- **Agent's role:** laid out the three options and the security trade-offs; the user chose magic link plus password.
- **Commits:** `66ded73`
- **Looking back:** to be filled in.

### D15. Auth rate limiting, CSP with nonces, and a proxy-aware client-IP trust model

- **When:** day 1
- **Area:** security
- **Context:** AGENTS.md requires rate limiting on sensitive endpoints and secure production defaults. The generated auth flows had none, and the app sits behind a proxy in production.
- **Options considered:** add a rate-limit dependency (e.g. Hammer); reuse the ETS-based `SkillpathAi.Guard` already built for the assistant; rely on the reverse proxy alone. For client IP: always trust `x-forwarded-for`; never trust it; trust it only when configured.
- **Choice:** reuse `Guard` through `SkillpathAiWeb.AuthRateLimit`, with per-IP and per-email limits (hashed identifiers) on password login, magic-link requests, registration and email change; the limit message is identical for known and unknown emails. `x-forwarded-for` (last entry) is trusted only when `TRUST_PROXY_HEADERS=true`. A `SecurityHeaders` plug sends a CSP with a per-request nonce for the one inline script; session cookie is `secure` in production.
- **Why:** no new dependency and no account-enumeration signal; spoofed forwarded headers cannot bypass limits by default. Trade-offs: counters are per node (documented), the CSP allows inline styles because LiveView/DaisyUI need them, and the CSP has not been verified in a real browser yet (a report-only mode exists for that).
- **Agent's role:** proposed and implemented; user approved proceeding with hardening.
- **Commits:** `4dba683` (carries the trailer but only the `Guard` move), `8789e4b` (the implementation itself; its message only names D16). A staging slip put the code in the second commit; history was left as is.
- **Looking back:** to be filled in.

### D16. Release packaging: Docker release that migrates and imports the taxonomy

- **When:** day 1
- **Area:** deployment
- **Context:** the app needs a reproducible production build; the skills taxonomy lives in `skills.json` and must be in the database for the app to work.
- **Options considered:** hand-written Dockerfile; `mix phx.gen.release --docker`; seeding manually after deploy.
- **Choice:** the generator's Dockerfile and release scripts, plus `skills.json` copied into the build (it is embedded at compile time) and `SkillpathAi.Release.migrate` now also runs the idempotent taxonomy import.
- **Why:** standard, reviewed layout; a fresh deploy is usable after the migrate step. Trade-off: the Docker image build itself has not been run in this environment; only the prod compile and the release scripts were checked.
- **Agent's role:** proposed and implemented.
- **Commits:** `8789e4b`
- **Looking back:** to be filled in.

### D17. Switch the assistant provider from Anthropic to OpenAI; key from environment

- **When:** day 1
- **Area:** AI integration
- **Context:** the user asked to use OpenAI instead of Anthropic and to provide a way to set the key. D5 had already made provider and model configurable.
- **Options considered:** server env var; per-user key stored encrypted in the DB; both. Default model `gpt-4.1` or `gpt-4o-mini`.
- **Choice:** replace the adapter with `Providers.OpenAI` (Chat Completions on `Req`, same timeouts, bounded retries and generic errors); key from `OPENAI_API_KEY` at runtime, with a gitignored `.env.local` loader for development; default model `gpt-4o-mini`, overridable by `ASSISTANT_MODEL`. The `Provider` behaviour, prompt, response validation and fallback are unchanged.
- **Why:** an env key keeps secrets out of the DB and the repo and needs no new encryption machinery. Trade-off: one shared key for the whole app, so usage is limited only by the existing per-user rate limits. Supersedes the model default in D5.
- **Agent's role:** implemented; the user chose the env-var approach and the model.
- **Commits:** to be filled in.
- **Looking back:** to be filled in.