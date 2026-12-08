defmodule SkillpathAi.Goals.Templates do
  @moduledoc """
  Curated goal templates for common engineering roles (decision D1).

  These are product content written by us, not data from `skills.json`:
  the required levels and reasons are our judgement and may be tuned. They
  reference taxonomy skills by name, resolved to ids **at compile time**, so a
  template naming a skill that is not in `skills.json` fails the build.
  Prerequisites are intentionally not listed; the analysis engine adds them
  from the dependency graph.
  """

  alias SkillpathAi.Skills.Importer

  @ids Map.new(Importer.source(), &{&1["name"], &1["id"]})

  # {skill name, required level 1..4, reason}
  @definitions [
    %{
      key: "frontend-engineer",
      title: "Frontend Engineer",
      kind: :role,
      description: "Build accessible, maintainable user interfaces for the web.",
      skills: [
        {"HTML", 3, "Semantic markup is the foundation of accessible interfaces."},
        {"CSS", 3, "Layout and styling are core day-to-day work."},
        {"JavaScript", 3, "The language of the browser."},
        {"TypeScript", 3, "Typed code keeps large front-end codebases maintainable."},
        {"React.js", 3, "The most widely used UI library for component-based apps."},
        {"Tailwind", 2, "Utility-first styling is common in modern front-end teams."},
        {"Jest", 2, "Front-end code needs automated unit tests."},
        {"REST API", 2, "Interfaces consume back-end APIs."},
        {"Git", 2, "Collaboration and code review run through version control."}
      ]
    },
    %{
      key: "backend-engineer-nodejs",
      title: "Backend Engineer (Node.js)",
      kind: :role,
      description: "Design and build server-side services and APIs with Node.js.",
      skills: [
        {"JavaScript", 3, "Node.js services are written in JavaScript."},
        {"TypeScript", 3, "Static types reduce defects in service code."},
        {"Node.js", 3, "The runtime for the services you build."},
        {"Express.js", 3, "A common framework for HTTP services."},
        {"REST API", 3, "Designing clear, consistent APIs is the core deliverable."},
        {"SQL", 3, "Most services persist data in relational databases."},
        {"PostgreSQL", 3, "A widely used production relational database."},
        {"Redis", 2, "Caching and queues are routine for scalable services."},
        {"JWT", 2, "Token-based authentication is a common API security pattern."},
        {"Docker", 2, "Services are packaged and deployed as containers."},
        {"Git", 2, "Collaboration and code review run through version control."}
      ]
    },
    %{
      key: "backend-engineer-python",
      title: "Backend Engineer (Python)",
      kind: :role,
      description: "Design and build server-side services and APIs with Python.",
      skills: [
        {"Python", 3, "The language the services are written in."},
        {"FastAPI", 3, "A modern framework for typed HTTP APIs."},
        {"REST API", 3, "Designing clear, consistent APIs is the core deliverable."},
        {"SQL", 3, "Most services persist data in relational databases."},
        {"PostgreSQL", 3, "A widely used production relational database."},
        {"Redis", 2, "Caching and queues are routine for scalable services."},
        {"JWT", 2, "Token-based authentication is a common API security pattern."},
        {"Docker", 2, "Services are packaged and deployed as containers."},
        {"Git", 2, "Collaboration and code review run through version control."}
      ]
    },
    %{
      key: "backend-engineer-java",
      title: "Backend Engineer (Java)",
      kind: :role,
      description: "Design and build enterprise services and APIs with Java and Spring Boot.",
      skills: [
        {"Java", 3, "The language the services are written in."},
        {"Spring Boot", 3, "The dominant framework for Java services."},
        {"REST API", 3, "Designing clear, consistent APIs is the core deliverable."},
        {"SQL", 3, "Most services persist data in relational databases."},
        {"PostgreSQL", 3, "A widely used production relational database."},
        {"Microservices", 2, "Enterprise Java systems are commonly split into services."},
        {"Docker", 2, "Services are packaged and deployed as containers."},
        {"Git", 2, "Collaboration and code review run through version control."}
      ]
    },
    %{
      key: "full-stack-javascript-engineer",
      title: "Full-Stack JavaScript Engineer",
      kind: :role,
      description: "Own features end to end across a React front end and a Node.js back end.",
      skills: [
        {"JavaScript", 3, "One language across the whole stack."},
        {"TypeScript", 3, "Shared types between client and server."},
        {"React.js", 3, "Builds the user interface."},
        {"Next.js", 2, "A common full-stack React framework."},
        {"Node.js", 3, "Runs the server side."},
        {"REST API", 3, "Connects the client and the server."},
        {"PostgreSQL", 2, "Persistent storage for application data."},
        {"Tailwind", 2, "Utility-first styling is common in modern stacks."},
        {"Docker", 2, "Reproducible environments and deployments."},
        {"Git", 3, "Full-stack work spans many branches and reviews."}
      ]
    },
    %{
      key: "devops-engineer",
      title: "DevOps Engineer",
      kind: :role,
      description: "Automate infrastructure, delivery pipelines and operations.",
      skills: [
        {"DevOps", 3, "The overall practice this role is built on."},
        {"Linux", 3, "Most servers and containers run Linux."},
        {"Bash", 3, "Automation and troubleshooting depend on the shell."},
        {"Git", 3, "Infrastructure and pipelines are managed as code."},
        {"Docker", 3, "Containers are the standard unit of deployment."},
        {"Kubernetes", 3, "The standard container orchestrator."},
        {"Terraform", 3, "Infrastructure as code for repeatable environments."},
        {"AWS", 3, "A leading cloud platform for hosting."},
        {"GitHub Actions", 3, "Automates build, test and deploy pipelines."},
        {"Grafana", 2, "Monitoring and dashboards keep systems observable."}
      ]
    },
    %{
      key: "qa-automation-engineer",
      title: "QA Automation Engineer",
      kind: :role,
      description: "Build automated tests that keep releases reliable.",
      skills: [
        {"Automation Testing", 3, "The core discipline of this role."},
        {"Playwright", 3, "A modern end-to-end browser testing tool."},
        {"Selenium", 2, "Widely used in existing test suites."},
        {"Postman", 3, "API tests are quick to write and valuable."},
        {"REST API", 2, "You test the services behind the interface."},
        {"JavaScript", 2, "Most modern test tooling is scripted in JavaScript."},
        {"GitHub Actions", 2, "Tests run automatically in the delivery pipeline."},
        {"Git", 2, "Test code is versioned and reviewed like any other code."}
      ]
    },
    %{
      key: "mobile-engineer-flutter",
      title: "Mobile Engineer (Flutter)",
      kind: :role,
      description: "Build cross-platform mobile apps with Flutter.",
      skills: [
        {"Dart", 3, "The language Flutter apps are written in."},
        {"Flutter", 3, "The framework for the app's interface and logic."},
        {"Firebase", 2, "Common back end for authentication and data in mobile apps."},
        {"REST API", 2, "Apps talk to back-end services."},
        {"Git", 2, "Collaboration and code review run through version control."}
      ]
    },
    %{
      key: "ai-engineer",
      title: "AI Engineer",
      kind: :role,
      description: "Build applications on top of large language models.",
      skills: [
        {"Python", 3, "The main language of the AI ecosystem."},
        {"AI Engineering", 3, "The overall practice of shipping LLM-based features."},
        {"OpenAI API", 3, "Hands-on experience calling hosted LLM APIs."},
        {"Prompt Engineering", 3, "Prompt design drives output quality."},
        {"RAG", 3, "Grounds answers in your own data."},
        {"LangChain", 2, "A common framework for composing LLM workflows."},
        {"REST API", 2, "AI features are exposed and consumed over APIs."},
        {"Git", 2, "Collaboration and code review run through version control."}
      ]
    }
  ]

  @templates Enum.map(@definitions, fn %{skills: skills} = definition ->
               resolved =
                 Enum.map(skills, fn {name, level, reason} ->
                   id =
                     Map.get(@ids, name) ||
                       raise ArgumentError,
                             "goal template #{definition.key} references unknown skill #{inspect(name)}"

                   level in 1..4 or
                     raise ArgumentError,
                           "invalid level #{level} for #{name} in #{definition.key}"

                   %{skill_id: id, required_level: level, reason: reason}
                 end)

               %{definition | skills: resolved}
             end)

  @doc "All templates, in display order."
  @spec all() :: [map()]
  def all, do: @templates

  @doc "Fetches a template by key."
  @spec get(String.t()) :: map() | nil
  def get(key), do: Enum.find(@templates, &(&1.key == key))
end
