# SkillPath AI

SkillPath AI is a developer skill assessment and personalized learning platform.

It helps developers understand their current technical capabilities, identify skill gaps for a target role or technology stack, and build structured learning roadmaps to achieve their goals.

## Features

- **Skill Profile:** Manage technical skills and proficiency levels.
- **Goal Management:** Define target roles, projects, and technology stacks.
- **Skill Gap Analysis:** Identify missing skills and proficiency gaps.
- **Learning Roadmap:** Generate ordered learning paths based on skill dependencies.
- **Progress Tracking:** Track completed skills and learning progress.
- **AI Learning Assistant:** Receive contextual learning guidance and recommendations.

## Technology Stack

- Elixir
- Phoenix Framework
- Phoenix LiveView
- PostgreSQL
- Ecto
- Tailwind CSS
- DaisyUI

The final architecture and dependency choices will be documented in ARCHITECTURE.md.

## Project Documentation

| Document | Description |
|---|---|
| [AGENTS.md](AGENTS.md) | Engineering guidelines and development standards |
| [PRODUCT_SPEC.md](PRODUCT_SPEC.md) | Product requirements and functionality |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Application architecture and technical design |
| [.worklog/README.md](.worklog/README.md) | Engineering decision log and rationale |

## Project Structure

The application will follow Phoenix conventions and a modular architecture.

The final directory structure will be established after the initial architecture review.

## Development Setup

Requirements: Elixir 1.20+ / Erlang OTP 29, PostgreSQL.

```
mix setup           # deps, database, assets
mix phx.server      # http://localhost:4000
mix precommit       # compile (warnings as errors), format, test
```

Database credentials default to `postgres` / `postgres` on localhost. Override with the standard `PGUSER` and `PGPASSWORD` environment variables (dev and test).

### AI assistant configuration

The assistant works without any AI service: it then gives deterministic guidance built from your gap analysis and roadmap. To enable AI answers, set environment variables (never commit them):

| Variable | Purpose |
|---|---|
| `ANTHROPIC_API_KEY` | Enables the AI provider. Without it the assistant uses the deterministic fallback. |
| `ASSISTANT_MODEL` | Optional model override (default `claude-sonnet-5-5`). |

The provider module, timeouts, retries, rate limits and circuit breaker are configured under `SkillpathAi.Assistant` in `config/config.exs`.

## Testing

Tests will be maintained using ExUnit and the Phoenix testing conventions.

## Security

Never commit credentials, API keys, access tokens, or other secrets.

Use environment variables and appropriate secret management for local development and production deployments.

## License

To be determined.