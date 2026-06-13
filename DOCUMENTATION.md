# xmode — Complete Application Documentation

> **xmode** is an AI-native, open-source project management and automation platform for software teams building with agents. It combines Linear-style project management with reusable automation skills, visual pipelines, isolated execution sandboxes, and Change Requests for GitHub and GitLab.
>
> License: AGPL-3.0 | Ruby 3.4.6 | Rails 8.0

---

## Table of Contents

1. [Overview](#1-overview)
2. [Technology Stack](#2-technology-stack)
3. [File Structure](#3-file-structure)
4. [Domain Model](#4-domain-model)
5. [Automation Model](#5-automation-model)
6. [Database Schema](#6-database-schema)
7. [Routing & Controllers](#7-routing--controllers)
8. [Services Layer](#8-services-layer)
9. [Background Jobs](#9-background-jobs)
10. [Frontend & UI](#10-frontend--ui)
11. [Integrations](#11-integrations)
12. [Authentication & SSO](#12-authentication--sso)
13. [Billing](#13-billing)
14. [Event System](#14-event-system)
15. [Security Model](#15-security-model)
16. [CI / CD Pipeline](#16-ci--cd-pipeline)
17. [Deployment (Kamal)](#17-deployment-kamal)
18. [Local Development Setup](#18-local-development-setup)
19. [Environment Variables Reference](#19-environment-variables-reference)
20. [Skill Authoring Guide](#20-skill-authoring-guide)
21. [Action Authoring Guide](#21-action-authoring-guide)
22. [Pipeline Authoring Guide](#22-pipeline-authoring-guide)
23. [Event SDK Integration](#23-event-sdk-integration)
24. [Backup & Restore](#24-backup--restore)
25. [Contributing](#25-contributing)

---

## 1. Overview

xmode is designed around a single key insight: software teams need automation that is **inspectable, reversible, and human-in-the-loop**. It is not a chat interface bolted onto a ticket tracker. It is a structured execution platform where AI agents operate through well-defined skills, actions, and pipelines — all with an audit trail, sandbox isolation, and a Change Request before anything lands in your codebase.

### Core concepts at a glance

| Concept | What it is |
|---|---|
| **Workspace** | Top-level tenant. Owns everything. |
| **Team** | Sub-group inside a workspace. Owns issues, cycles, and views. |
| **Project** | A body of work spanning cycles, with a repository connection. |
| **Issue** | The primary unit of work (Linear-style). |
| **Cycle** | Time-boxed sprint. Issues belong to cycles. |
| **Skill** | A reusable team playbook describing a capability. |
| **Agent** | Reusable AI operating contract (system prompt, model, tools). |
| **Action** | Executable primitive: binds a skill + agent + provider + schemas. |
| **Pipeline** | Directed graph of actions with conditional edges and interactive nodes. |
| **Run** | One execution of a pipeline, with logs, artifacts, and a sandbox. |
| **Agent Swarm** | Multi-agent coordination definition and its execution record. |
| **Change Request** | A branch + Pull/Merge Request opened by any code-changing run. |
| **Sandbox** | Isolated worktree or Docker container that code runs inside. |
| **Event** | Incoming signal from a webhook, integration, or application SDK. |

---

## 2. Technology Stack

### Backend
| Library | Purpose |
|---|---|
| Ruby 3.4.6 | Language runtime |
| Rails 8.0 | Web framework |
| Puma | Web server |
| Thruster | HTTP caching and compression layer in front of Puma |
| Solid Queue | Database-backed background job queue |
| Solid Cache | Database-backed cache store |
| Solid Cable | Database-backed ActionCable adapter |
| SQLite | Primary database for local development |
| PostgreSQL | Primary database for production |
| bcrypt | Password hashing (`has_secure_password`) |
| ActiveRecord Encryption | Column-level encryption for tokens and secrets |
| json_schemer | JSON Schema validation for action/skill contracts |
| redcarpet | Markdown rendering for in-app docs |
| stripe | Stripe billing client |
| httparty | HTTP client for external provider calls |

### Frontend
| Library | Purpose |
|---|---|
| Phlex + phlex-rails | Server-rendered component system |
| Tailwind CSS + tailwindcss-rails | Utility-first styling |
| tailwind_merge | Conflict-free Tailwind class merging in components |
| Stimulus | Lightweight JS controllers |
| Turbo | SPA-like page acceleration and streams |
| Importmap | JavaScript dependency management without a bundler |

### Infrastructure
| Tool | Purpose |
|---|---|
| Docker | Container build and runner execution |
| Kamal | Production deployment orchestration |
| Thruster | Production HTTP proxy |
| GitHub Actions | CI (scan, lint, test) |
| GitHub App | Repository import, branch push, PR creation |
| GitLab | Alternative repository provider |
| Stripe | Billing and subscription management |

---

## 3. File Structure

```
.
├── app/
│   ├── assets/
│   │   ├── builds/              # Compiled Tailwind output (tailwind.css)
│   │   ├── images/
│   │   ├── stylesheets/
│   │   │   └── application.css
│   │   └── tailwind/
│   │       └── application.css  # Tailwind entry point
│   │
│   ├── components/              # Phlex UI components
│   │   ├── base.rb              # Base component class
│   │   ├── metric_card.rb       # Dashboard metric card component
│   │   └── ruby_ui/
│   │       └── base.rb          # RubyUI base class
│   │
│   ├── controllers/             # Rails controllers (one per resource)
│   │   ├── application_controller.rb
│   │   ├── authenticated_controller.rb   # Base for auth-required routes
│   │   ├── admin_controller.rb
│   │   ├── action_definitions_controller.rb
│   │   ├── agent_swarm_runs_controller.rb
│   │   ├── app_controller.rb
│   │   ├── audit_events_controller.rb
│   │   ├── automations_controller.rb
│   │   ├── billings_controller.rb
│   │   ├── change_requests_controller.rb
│   │   ├── code_model_profiles_controller.rb
│   │   ├── codex_sessions_controller.rb
│   │   ├── cycles_controller.rb
│   │   ├── docs_controller.rb
│   │   ├── event_rules_controller.rb
│   │   ├── events_controller.rb
│   │   ├── home_controller.rb
│   │   ├── integrations_controller.rb
│   │   ├── invitations_controller.rb
│   │   ├── issues_controller.rb
│   │   ├── password_resets_controller.rb
│   │   ├── pipeline_codex_messages_controller.rb
│   │   ├── pipeline_definitions_controller.rb
│   │   ├── pipeline_runs_controller.rb
│   │   ├── projects_controller.rb
│   │   ├── registrations_controller.rb
│   │   ├── repository_connections_controller.rb
│   │   ├── run_messages_controller.rb
│   │   ├── sandbox_commands_controller.rb
│   │   ├── sandbox_sessions_controller.rb
│   │   ├── saved_views_controller.rb
│   │   ├── schedules_controller.rb
│   │   ├── sessions_controller.rb
│   │   ├── settings_controller.rb
│   │   ├── skill_definitions_controller.rb
│   │   ├── sso_providers_controller.rb
│   │   ├── sso_sessions_controller.rb
│   │   ├── stripe_webhooks_controller.rb
│   │   ├── workspaces_controller.rb
│   │   └── webhooks/
│   │       └── events_controller.rb  # Signed webhook intake
│   │
│   ├── helpers/
│   │   ├── application_helper.rb
│   │   └── pipeline_runs_helper.rb
│   │
│   ├── javascript/
│   │   ├── application.js
│   │   └── controllers/          # Stimulus controllers
│   │       ├── application.js
│   │       ├── hello_controller.js
│   │       ├── index.js
│   │       ├── markdown_editor_controller.js
│   │       ├── pipeline_graph_controller.js   # Visual pipeline canvas
│   │       ├── run_chat_controller.js          # Live run chat
│   │       ├── side_panel_controller.js
│   │       └── theme_controller.js             # Dark/light mode toggle
│   │
│   ├── jobs/                     # Active Job / Solid Queue workers
│   │   ├── application_job.rb
│   │   ├── admin_model_request_job.rb
│   │   ├── agent_swarm_runner_job.rb
│   │   ├── codex_session_message_job.rb
│   │   ├── event_matcher_job.rb
│   │   ├── pipeline_runner_job.rb
│   │   └── schedule_dispatch_job.rb
│   │
│   ├── mailers/
│   │   └── application_mailer.rb
│   │
│   ├── models/                   # ActiveRecord models
│   │   ├── application_record.rb
│   │   ├── action_definition.rb
│   │   ├── action_run_step.rb
│   │   ├── admin_model_request.rb
│   │   ├── agent_definition.rb
│   │   ├── agent_swarm_definition.rb
│   │   ├── agent_swarm_membership.rb
│   │   ├── agent_swarm_run.rb
│   │   ├── ai_access.rb
│   │   ├── approval.rb
│   │   ├── audit_event.rb
│   │   ├── automation_run.rb
│   │   ├── billing_subscription.rb
│   │   ├── catalog_version.rb
│   │   ├── change_request.rb
│   │   ├── code_model_profile.rb
│   │   ├── codex_session.rb
│   │   ├── codex_session_message.rb
│   │   ├── cycle.rb
│   │   ├── event.rb
│   │   ├── event_rule.rb
│   │   ├── execution_environment.rb
│   │   ├── goal.rb
│   │   ├── integration_account.rb
│   │   ├── invitation.rb
│   │   ├── issue.rb
│   │   ├── issue_label.rb
│   │   ├── issue_relation.rb
│   │   ├── issue_status.rb
│   │   ├── label.rb
│   │   ├── membership.rb
│   │   ├── objective.rb
│   │   ├── pipeline_definition.rb
│   │   ├── pipeline_run.rb
│   │   ├── plan_record.rb
│   │   ├── project.rb
│   │   ├── repository_connection.rb
│   │   ├── run_artifact.rb
│   │   ├── run_log.rb
│   │   ├── run_message.rb
│   │   ├── sandbox_command.rb
│   │   ├── sandbox_session.rb
│   │   ├── saved_view.rb
│   │   ├── schedule.rb
│   │   ├── skill_definition.rb
│   │   ├── sso_identity.rb
│   │   ├── sso_provider.rb
│   │   ├── team.rb
│   │   ├── user.rb
│   │   ├── workspace.rb
│   │   └── concerns/
│   │       └── catalog_versioning.rb   # Shared semantic versioning concern
│   │
│   ├── services/                 # Plain Ruby service objects
│   │   ├── application_service.rb
│   │   ├── markdown_renderer.rb
│   │   ├── workspace_defaults.rb
│   │   ├── agent_swarms/
│   │   │   └── runner.rb                  # Multi-agent swarm orchestrator
│   │   ├── audit/
│   │   │   └── recorder.rb                # Writes audit_events
│   │   ├── billing/
│   │   │   ├── stripe_checkout.rb         # Creates Stripe checkout sessions
│   │   │   ├── stripe_portal.rb           # Creates Stripe billing portal links
│   │   │   └── usage_recorder.rb          # Records automation minute usage
│   │   ├── catalog/
│   │   │   ├── markdown_codec.rb          # Skill/action YAML↔markdown
│   │   │   ├── seeder.rb                  # Seeds built-in catalog entries
│   │   │   ├── skill_releaser.rb          # Cuts a new catalog version
│   │   │   ├── versions.rb                # Selects latest semantic version
│   │   │   └── yaml_codec.rb              # Serializes/deserializes YAML catalog
│   │   ├── change_requests/
│   │   │   ├── builder.rb                 # Opens PRs/MRs from a run
│   │   │   ├── local_branch_packager.rb   # Packages local worktree branch
│   │   │   └── remote_branch_packager.rb  # Packages remote branch
│   │   ├── codex_sdk/
│   │   │   ├── runner.rb                  # Codex CLI / cloud session runner
│   │   │   └── session.rb                 # Manages Codex session lifecycle
│   │   ├── demo/
│   │   │   ├── agent_simulator.rb         # Fake agent output for demo runs
│   │   │   └── planet_express_seeder.rb   # Seeds the Planet Express demo workspace
│   │   ├── events/
│   │   │   └── rule_matcher.rb            # Matches events to EventRules
│   │   ├── integrations/
│   │   │   ├── github_app_credentials.rb       # Reads GitHub App env config
│   │   │   ├── github_app_installation_token.rb # Exchanges installation tokens
│   │   │   ├── github_app_jwt.rb               # Mints GitHub App JWTs
│   │   │   ├── github_app_manifest.rb          # Builds GitHub App manifest
│   │   │   ├── github_app_manifest_conversion.rb # Converts manifest callback
│   │   │   ├── github_client.rb                # GitHub REST client
│   │   │   ├── github_repository_sync.rb       # Syncs repos from GitHub
│   │   │   ├── gitlab_client.rb                # GitLab REST client
│   │   │   ├── gitlab_repository_sync.rb       # Syncs repos from GitLab
│   │   │   ├── provider_token.rb               # Resolves provider token
│   │   │   └── repository_sync.rb              # Provider-agnostic sync façade
│   │   ├── invitations/
│   │   │   └── accepter.rb               # Handles invitation acceptance
│   │   ├── onboarding/
│   │   │   └── signup.rb                 # Creates workspace + membership on signup
│   │   ├── pipelines/
│   │   │   ├── graph_navigator.rb        # Traverses the pipeline graph DAG
│   │   │   └── runner.rb                 # Executes a PipelineRun step-by-step
│   │   ├── providers/
│   │   │   ├── code_model_client.rb      # Calls a configured CodeModelProfile
│   │   │   ├── codex_provider.rb         # Codex / OpenAI Responses API provider
│   │   │   ├── local_model_client.rb     # Calls an Ollama-compatible endpoint
│   │   │   ├── local_model_provider.rb   # LocalModel action provider
│   │   │   ├── openai_responses_client.rb # OpenAI Responses API HTTP client
│   │   │   └── registry.rb               # Routes action provider to implementation
│   │   ├── runners/
│   │   │   └── local_shell.rb            # Executes shell actions in worktrees
│   │   ├── sandboxes/
│   │   │   ├── command_runner.rb         # Runs commands inside a sandbox session
│   │   │   ├── file_inventory.rb         # Lists files in a sandbox
│   │   │   └── starter.rb                # Provisions a sandbox session
│   │   ├── sso/
│   │   │   ├── authenticator.rb          # Validates OIDC callback
│   │   │   └── oidc_client.rb            # OIDC discovery and token exchange
│   │   └── workspace_seeds/
│   │       └── marcin_workspace_seeder.rb  # Personal dev workspace seed
│   │
│   └── views/                    # ERB templates (organized by resource)
│
├── config/
│   ├── application.rb            # App config
│   ├── boot.rb
│   ├── cable.yml                 # ActionCable → SolidCable
│   ├── cache.yml                 # Cache store → SolidCache
│   ├── database.yml              # SQLite dev / PostgreSQL production
│   ├── deploy.yml                # Kamal deploy config
│   ├── deploy.oracle-linux.yml   # Oracle Linux variant
│   ├── environment.rb
│   ├── importmap.rb              # JS importmap pins
│   ├── puma.rb
│   ├── queue.yml                 # SolidQueue config
│   ├── recurring.yml             # Recurring job schedules
│   ├── routes.rb                 # Full route tree
│   ├── storage.yml               # ActiveStorage config
│   ├── credentials.yml.enc       # Encrypted credentials
│   ├── master.key                # Credentials master key (never commit)
│   ├── environments/
│   │   ├── development.rb
│   │   ├── production.rb
│   │   └── test.rb
│   ├── initializers/             # Startup initializers
│   └── locales/
│       └── en.yml
│
├── db/
│   ├── schema.rb                 # Canonical schema (auto-generated)
│   ├── cable_schema.rb           # SolidCable schema
│   ├── cache_schema.rb           # SolidCache schema
│   ├── queue_schema.rb           # SolidQueue schema
│   ├── seeds.rb                  # Main seed entry point
│   ├── seeds/
│   │   ├── demo_planet_express.rb  # Planet Express demo workspace
│   │   └── marcin_workspace.rb     # Developer personal workspace
│   └── migrate/                  # Ordered migration files
│
├── docs/                         # In-app markdown documentation
│   ├── action-authoring.md
│   ├── agent-workflow-plan.md
│   ├── architecture-plan.md
│   ├── automation-model.md
│   ├── backup-restore.md
│   ├── commercialization-plan.md
│   ├── contributing.md
│   ├── domain-model.md
│   ├── event-sdks.md
│   ├── implementation-goal.md
│   ├── implementation-roadmap.md
│   ├── pipeline-authoring.md
│   ├── product-plan.md
│   ├── security-model.md
│   ├── self-hosting.md
│   └── skill-authoring.md
│
├── .github/
│   ├── dependabot.yml
│   └── workflows/
│       └── ci.yml                # GitHub Actions CI pipeline
│
├── .kamal/                       # Kamal secrets and hooks
│   ├── secrets
│   ├── secrets-common
│   ├── postgres-password
│   ├── active-record-encryption-*  # Encryption key files
│   └── hooks/                    # Kamal lifecycle hooks
│
├── Dockerfile                    # Multi-stage production image
├── Gemfile / Gemfile.lock
├── Procfile.dev                  # Dev process: web + CSS watcher
├── Rakefile
├── README.md
├── .ruby-version                 # 3.4.6
├── .tool-versions                # mise version pins
├── .rspec
├── .rubocop.yml
└── .dockerignore
```

---

## 4. Domain Model

The domain is workspace-scoped. Every record that belongs to a tenant carries a `workspace_id`.

### 4.1 Workspace

The root tenant. A workspace has a unique `slug`, a `billing_plan` (community / team / enterprise), an optional Stripe `customer_id`, and a `webhook_secret` used to authenticate inbound event payloads. A workspace owns every other record in the system.

### 4.2 Team

Teams are organizational sub-groups within a workspace. They own issues, issue statuses, cycles, and saved views. A workspace can have multiple teams. The `key` is a short uppercase identifier like `ENG`.

### 4.3 Membership

Connects a `User` to a `Workspace` and optionally to a `Team`. Roles: **owner**, **admin**, **member**, **viewer**. Roles provide default permission sets; sensitive automation operations (run shell action, approve Change Requests, manage integrations) are permission-gated independently.

### 4.4 User

Email + password (`has_secure_password`). Stores `theme_preference` (system / dark / light), `last_sign_in_at`, and a one-time `password_reset_token`. Demo accounts set `demo: true` and are seeded during startup.

### 4.5 Project

A body of work within a team. Projects have a short `key` (like `API`), a `status` (planned / active / completed / paused), and an optional `repository_url`. They aggregate issues, goals, pipeline runs, sandbox sessions, change requests, and events.

### 4.6 Cycle

A Linear-style sprint. Belongs to a team. Has `starts_on` / `ends_on` dates and a status (planned / active / completed). Issues are assigned to cycles.

### 4.7 Issue

The primary unit of work. Each issue gets a workspace-unique `identifier` (e.g. `ENG-42`). Fields include title, description, priority (urgent / high / medium / low), estimate, assignee, due date, project, cycle, parent issue, sub-issues, labels, and an `issue_status`. Issue relations (blocks / blocked-by / related / duplicates) are stored in `issue_relations`.

### 4.8 IssueStatus

Per-team workflow states. Each status has a `category` (backlog / in_progress / completed / cancelled / triage) and a `position` for ordering. Teams start with seeded defaults.

### 4.9 Label

Free-form color tags scoped to a workspace. Applied to issues through `issue_labels`.

### 4.10 SavedView

Named filters for the issues list. Belong to a workspace and optionally a team. Encoded as a JSON `filters` object.

### 4.11 Objective, Plan, Goal

Lightweight intent/outcome records that can attach to pipeline runs, swarm runs, issues, and projects via polymorphic associations:

- **Objective** — the desired outcome in plain language.
- **PlanRecord** — the proposed strategy.
- **Goal** — a measurable success criterion.

These are optional; pipelines and actions declare which context they require.

---

## 5. Automation Model

The automation stack has four layers, each building on the previous.

```
Skill  ──►  Agent  ──►  Action  ──►  Pipeline  ──►  Run
(playbook)  (AI ops)    (primitive)   (graph)        (execution)
```

### 5.1 Skill

`SkillDefinition` — A versioned team playbook. Describes **what** the team trusts xmode to do.

Key fields:
- `key` — unique identifier (e.g. `software-implementation`)
- `version` — semantic version (e.g. `1.0.0`)
- `category` — organizational grouping
- `instructions` — full operating instructions
- `objective_template` — default objective text for actions that use this skill
- `plan_template` — fallback plan when the objective is unclear
- `input_schema` / `output_schema` — JSON Schema contracts
- `best_practices` — short operational rules shown inside run context
- `builtin` — true for catalog entries seeded by xmode

Skills can be imported/exported as YAML or markdown. The `Catalog::Versions` service resolves the latest semantic version when an action references a skill by key without a pinned version.

### 5.2 Agent

`AgentDefinition` — A reusable AI operating contract. Describes **how** AI should work, not what to work on.

Key fields:
- `key`, `name`, `version`, `category`
- `runtime` — `model` (default), `codex`, `local`
- `model` — model name preference (e.g. `gpt-5.5`, `qwen3-coder:30b`)
- `system_prompt` — full base system prompt
- `system_prompt_append` — appended to the parent agent's prompt
- `parent_agent_definition_id` — enables prompt inheritance
- `tools` — JSON array of tool names the agent may use
- `settings`, `metadata`
- `builtin`

Agents form a hierarchy through `parent_agent_definition_id`. A child agent composes the parent's effective prompt with its own `system_prompt_append`, keeping shared rules in one base agent while allowing specialized agents (planning, implementation, verification, review) to extend without repeating the full prompt.

### 5.3 Action

`ActionDefinition` — The executable primitive. Binds a skill, an optional agent, a provider, schemas, permissions, and runtime policy into something a pipeline can execute.

Key fields:
- `key`, `name`, `version`, `category`
- `provider` — one of: `manual`, `local_shell`, `codex`, `codex_cloud`, `openai`, `code_model`, `local_model`, `ollama`, `anthropic`, `claude`, `github_actions`, `gitlab_ci`, `mcp`
- `skill_definition_id` — the linked skill
- `agent_definition_id` — the optional linked agent
- `input_schema` / `output_schema` — JSON Schema (validated by `json_schemer`)
- `defaults` — default input values
- `runtime_config` — provider-specific config (e.g. `{"mode": "live", "model": "gpt-5.5"}`)
- `timeout_seconds` — default 600
- `retry_policy`, `artifact_policy`
- `requires_objective` — default true
- `plan_required_when_objective_unclear` — default true
- `objective_template`, `plan_template`, `execution_guidance`
- `best_practices`
- `builtin`

When an action runs, `input_context_for(pipeline_run)` assembles the full context object passed to the provider: it merges the pipeline run's input, resolves the objective from a template if missing, and injects skill and agent context.

**Built-in action categories:**

| Category | Examples |
|---|---|
| `planning` | Plan Story, Verify Plan, Revise Plan |
| `coding` | Code, Update Dependencies |
| `verification` | Run Tests, Run Security Scan |
| `review` | Review Diff, Review Change Request |
| `release` | Release |
| `incident` | Handle Event |
| `maintenance` | Update Dependencies |
| `manual` | Manual Approval, Approve Plan, Reject Plan |

### 5.4 Agent Swarm

`AgentSwarmDefinition` + `AgentSwarmMembership` — Describes how multiple agents coordinate.

Swarm definition fields:
- `key`, `name`, `version`, `category`
- `strategy` — `coordinated`, `parallel`, `review_board`, `handoff`
- `coordinator_agent_definition_id` — the agent that orchestrates
- `coordination_prompt` — instructions for the coordinator

Membership fields:
- `role` — `coordinator`, `member`, `reviewer`, etc.
- `position` — ordering within the swarm
- `instructions_append` — member-specific prompt additions

Execution is via `AgentSwarmRun`, which snapshots the definition at run start and accumulates `member_results` and a `result_summary`. `AgentSwarms::Runner` is the service that drives execution.

### 5.5 Pipeline

`PipelineDefinition` — A versioned directed acyclic graph of actions.

Key fields:
- `key`, `name`, `version`
- `graph` — JSON object with `nodes` and `edges`
- `required_context` — declares what the pipeline needs (objective, plan, repository, issue, etc.)
- `triggers` — event rules that auto-launch this pipeline
- `permissions` — required permission tokens
- `builtin`

**Node types:**

| Type | Description |
|---|---|
| `action` | Executes an `ActionDefinition`. References by `action_key`/`action_version` or `action_id`. |
| `decision` | Presents a multiple-choice question in the run chat. Pauses the run. |
| `follow_up` | Asks an open-ended clarification question. Pauses the run. |
| `goal_check` | Checks named success criteria. Pauses the run. |

**Edges** connect node outputs to next nodes and may carry conditions such as `success`, `failed`, `approved`, `rejected`, or custom expressions over output values.

`Pipelines::GraphNavigator` handles DAG traversal and condition evaluation. `PipelineDefinition` validates the graph shape (unique node IDs, valid action references, required fields per node type) before save.

**Built-in pipelines:**

- Implement Issue
- Update Dependencies
- Fix Failing Build
- Handle Production Event
- Review Change Request
- Release Project

Pipelines can be imported/exported as YAML from the Pipelines screen.

### 5.6 Pipeline Run

`PipelineRun` — One execution of a pipeline.

Key fields:
- `status` — `queued` → `running` → `completed` / `failed` / `waiting_for_approval` / `waiting_for_input` / `cancelled`
- `trigger` — `manual`, `scheduled`, `event`, `api`
- `input_context` — the resolved input hash at run start
- `pipeline_snapshot` — frozen copy of the pipeline definition JSON
- `automation_seconds_used` — metered for billing

A run owns: `action_run_steps`, `run_messages`, `run_logs`, `run_artifacts`, `approvals`, `sandbox_sessions`, `codex_sessions`, and optionally a `change_request`.

**Runner lifecycle** (`Pipelines::Runner`):

1. Marks run as `running`, records start time.
2. Iterates `graph.nodes` in topological order using `GraphNavigator`.
3. For each node:
   - **manual** provider → creates an `Approval` and a `choice_question` run message, pauses the run at `waiting_for_approval`.
   - **local_shell** provider → calls `Runners::LocalShell`, captures output, continues or fails.
   - **other providers** → calls `Providers::Registry`, handles `needs_input`, `failed`, or `completed`.
4. When a code-changing step produces `changed_files_count > 0`, automatically calls `ChangeRequests::Builder`.
5. On completion, records billing usage via `Billing::UsageRecorder` and writes an audit event.
6. Interactive nodes (decision / follow_up / goal_check) pause the run, post a `run_message`, and wait for user reply via `RunMessagesController`.

### 5.7 AutomationRun

`AutomationRun` — The canonical run envelope across both pipeline runs and swarm runs. Provides a unified queue view without coupling the data model. Each `PipelineRun` and `AgentSwarmRun` syncs its status, title, and timestamps to a corresponding `AutomationRun`.

### 5.8 Sandbox

`SandboxSession` + `SandboxCommand` — Isolated execution environment for code-changing actions.

Session kinds: `docker_worktree` (default), others planned.  
Session fields: `worktree_path`, `container_id`, `status` (provisioning → ready → running → stopped → expired), `expires_at`.

Commands inside a session record `stdout`, `stderr`, `exit_status`, and timing. `Sandboxes::Starter` provisions the session; `Sandboxes::CommandRunner` executes commands; `Sandboxes::FileInventory` lists the worktree.

### 5.9 Change Request

`ChangeRequest` — xmode's neutral abstraction over GitHub PRs and GitLab MRs.

Fields: `provider` (github / gitlab), `branch_name`, `title`, `status` (draft / open / merged / closed), `external_id`, `url`, `checks` (CI status summary).

`ChangeRequests::Builder` is called automatically when a run produces changed files. It calls `LocalBranchPackager` or `RemoteBranchPackager` and then the appropriate provider client.

### 5.10 Codex Session

`CodexSession` — Tracks an OpenAI Codex CLI or Codex Cloud session.

Fields: `runtime` (cloud_subscription / docker_cli), `model`, `title`, `objective`, `cloud_environment_id`, `cloud_task_id`, `branch`, `working_directory`, `sandbox_mode`, `approval_policy`.

Sessions accumulate `CodexSessionMessage` records (role: user / assistant, status: queued / running / completed / failed). `CodexSdk::Runner` and `CodexSdk::Session` manage the lifecycle.

---

## 6. Database Schema

All tables use SQLite integer primary keys in development and PostgreSQL in production. Migrations are timestamped and grouped by feature batch.

### Core tables

| Table | Key columns |
|---|---|
| `workspaces` | `name`, `slug` (unique), `billing_plan`, `stripe_customer_id`, `webhook_secret` (unique) |
| `users` | `email` (unique), `password_digest`, `theme_preference`, `demo`, `password_reset_token` |
| `memberships` | `workspace_id`, `team_id`, `user_id`, `role` — unique on `(workspace, team, user)` |
| `teams` | `workspace_id`, `name`, `key` — unique on `(workspace, key)` |
| `invitations` | `workspace_id`, `email`, `role`, `token` (unique), `expires_at` |
| `sso_providers` | `workspace_id`, `provider_type`, `issuer`, `client_id`, `client_secret_ciphertext`, `email_domain` |
| `sso_identities` | `user_id`, `sso_provider_id`, `provider_uid` (unique per provider) |

### Project management tables

| Table | Key columns |
|---|---|
| `projects` | `workspace_id`, `team_id`, `title`, `key`, `status`, `repository_url` |
| `cycles` | `workspace_id`, `team_id`, `name`, `starts_on`, `ends_on`, `status` |
| `issues` | `workspace_id`, `team_id`, `identifier` (unique per workspace), `title`, `priority`, `estimate`, `parent_id` |
| `issue_statuses` | `team_id`, `name`, `category`, `position` |
| `labels` | `workspace_id`, `name`, `color` |
| `issue_labels` | join: `issue_id` + `label_id` |
| `issue_relations` | `source_issue_id`, `target_issue_id`, `relation_type` |
| `saved_views` | `workspace_id`, `team_id`, `name`, `key`, `view_type`, `filters` JSON |
| `objectives` | polymorphic `objectiveable` |
| `plan_records` | polymorphic `plannable`, `status` |
| `goals` | polymorphic `goalable`, `metric`, `target_value`, `current_value` |

### Automation catalog tables

| Table | Key columns |
|---|---|
| `skill_definitions` | `workspace_id`, `key`, `version` — unique on `(workspace, key, version)` |
| `agent_definitions` | `workspace_id`, `key`, `version`, `parent_agent_definition_id`, `runtime`, `model`, `system_prompt` |
| `agent_swarm_definitions` | `workspace_id`, `key`, `version`, `strategy`, `coordinator_agent_definition_id` |
| `agent_swarm_memberships` | `agent_swarm_definition_id`, `agent_definition_id`, `role`, `position` |
| `action_definitions` | `workspace_id`, `key`, `version`, `provider`, `skill_definition_id`, `agent_definition_id` |
| `pipeline_definitions` | `workspace_id`, `key`, `version`, `graph` JSON, `triggers` JSON |
| `catalog_versions` | polymorphic `versionable`, `key`, `version`, `revision`, `snapshot` JSON |

### Execution tables

| Table | Key columns |
|---|---|
| `automation_runs` | `workspace_id`, `execution_type` + `execution_id` (polymorphic), `kind`, `status`, `trigger` |
| `pipeline_runs` | `workspace_id`, `pipeline_definition_id`, `status`, `trigger`, `input_context` JSON, `pipeline_snapshot` JSON |
| `agent_swarm_runs` | `workspace_id`, `agent_swarm_definition_id`, `status`, `objective`, `swarm_snapshot` JSON, `member_results` JSON |
| `action_run_steps` | `pipeline_run_id`, `action_definition_id`, `name`, `status`, `position`, `input_json`, `output_json`, `action_snapshot` |
| `approvals` | `pipeline_run_id`, `action_run_step_id`, `user_id`, `status`, `decision` |
| `run_messages` | `pipeline_run_id`, `action_run_step_id`, `role`, `kind`, `status`, `content`, `payload` JSON |
| `run_logs` | `pipeline_run_id`, `action_run_step_id`, `level`, `message` |
| `run_artifacts` | `pipeline_run_id`, `action_run_step_id`, `name`, `path`, `content_type`, `byte_size` |
| `sandbox_sessions` | `workspace_id`, `pipeline_run_id`, `kind`, `status`, `worktree_path`, `container_id` |
| `sandbox_commands` | `sandbox_session_id`, `pipeline_run_id`, `command`, `stdout`, `stderr`, `exit_status` |
| `codex_sessions` | `workspace_id`, `pipeline_run_id`, `sandbox_session_id`, `runtime`, `model`, `objective` |
| `codex_session_messages` | `codex_session_id`, `user_id`, `role`, `status`, `content`, `response` |
| `change_requests` | `workspace_id`, `pipeline_run_id`, `repository_connection_id`, `provider`, `branch_name`, `status`, `url` |
| `execution_environments` | `workspace_id`, `project_id`, `kind`, `status`, `name` |

### Supporting tables

| Table | Key columns |
|---|---|
| `events` | `workspace_id`, `source`, `event_type`, `title`, `severity`, `status`, `payload` JSON, `normalized` JSON |
| `event_rules` | `workspace_id`, `pipeline_definition_id`, `source`, `event_type`, `conditions` JSON, `active` |
| `schedules` | `workspace_id`, `pipeline_definition_id`, polymorphic `schedulable`, `kind`, `run_at`, `cron`, `status` |
| `integration_accounts` | `workspace_id`, `provider`, `name`, `token_ciphertext`, `status` |
| `repository_connections` | `workspace_id`, `integration_account_id`, `provider`, `name`, `full_name`, `url`, `default_branch` |
| `code_model_profiles` | `workspace_id`, `provider`, `model`, `base_url`, `api_key_ciphertext`, `default_profile` |
| `audit_events` | `workspace_id`, `user_id`, polymorphic `auditable`, `action`, `severity`, `source`, `ip_address` |
| `billing_subscriptions` | `workspace_id`, `plan`, `status`, `stripe_subscription_id`, `seats`, `automation_minutes_used` |
| `admin_model_requests` | `workspace_id`, `user_id`, `code_model_profile_id`, `runtime`, `model`, `prompt`, `answer` |

---

## 7. Routing & Controllers

All routes are defined in `config/routes.rb`. The structure below is annotated:

### Public routes (no authentication required)

```
GET  /                      → home#index          Marketing or app dashboard
GET  /product               → home#product
GET  /pricing               → home#pricing
GET  /open-source           → home#open_source
GET  /security              → home#security
GET  /privacy               → home#privacy
GET  /terms                 → home#terms
GET  /docs                  → docs#index          In-app markdown docs
GET  /docs/:id              → docs#show

GET  /signup                → registrations#new
POST /signup                → registrations#create
GET  /login                 → sessions#new
POST /login                 → sessions#create
POST /demo/:workspace       → sessions#demo       One-click demo login
DELETE /logout              → sessions#destroy

GET|POST /password_resets/...   → password_resets# ...

GET  /sso/start             → sso_sessions#start
GET  /sso/callback/:provider_id → sso_sessions#callback

GET  /up                    → rails/health#show   Health check endpoint
POST /stripe/webhooks       → stripe_webhooks#create
POST /webhooks/events/:workspace_slug/:source → webhooks/events#create
```

### Authenticated routes

All routes below require a valid session. `AuthenticatedController` is the base class.

```
GET  /app               → app#show               Main app shell
GET  /settings          → settings#show

GET  /automations       → automations#index       Unified run queue

GET  /admin             → admin#show
GET  /admin/qwen        → admin#qwen
POST /admin/qwen        → admin#ask_qwen          Admin model playground

# Workspaces
GET  /workspaces/new    → workspaces#new
POST /workspaces        → workspaces#create
POST /workspaces/:id/switch → workspaces#switch

# Projects
GET|POST|PATCH /projects/...
POST /projects/:id/run_sandbox

# Cycles, Issues, Events, EventRules, SavedViews
# Standard CRUD (no destroy for Issues, Events, Cycles, Views)

# Skills
GET  /skills/home       → skill_definitions#home
GET|POST|PATCH /skills/...
GET  /skills/:id/export
GET  /skills/:id/source
PATCH /skills/:id/source
POST /skills/:id/release
GET|POST /skills/import

# Actions
GET  /actions/home      → action_definitions#home
GET|POST|PATCH /actions/...
GET  /actions/:id/export
GET  /actions/:id/source
PATCH /actions/:id/source
GET|POST /actions/import

# Pipelines
GET  /pipelines/home    → pipeline_definitions#home
GET|POST|PATCH /pipelines/...
POST /pipelines/:id/run
GET|POST /pipelines/import
GET  /pipelines/:id/export

# Runs
GET  /runs              → pipeline_runs#index     All runs across workspace
GET  /pipeline_runs/:id → pipeline_runs#show
POST /pipeline_runs/:id/approve
POST /pipeline_runs/:id/reject
POST /pipeline_runs/:id/resume
POST /pipeline_runs/:id/cancel
POST /pipeline_runs/:id/run_messages                   → run_messages#thread
POST /pipeline_runs/:id/run_messages/:id               → run_messages#create
POST /pipeline_runs/:id/codex_messages                 → pipeline_codex_messages#create
POST /pipeline_runs/:id/sandbox_sessions/:id/commands  → sandbox_commands#create

# Agent Swarm Runs
POST /agent_swarm_runs      → agent_swarm_runs#create
GET  /agent_swarm_runs/:id  → agent_swarm_runs#show
POST /agent_swarm_runs/:id/cancel

# Sandboxes
GET|POST /sandboxes/...
GET /sandboxes/:id
POST /sandboxes/:id/stop

# Schedules
GET|POST|PATCH /schedules/...

# Change Requests
GET /change_requests
GET /change_requests/:id

# Codex Sessions
GET|POST /codex_sessions/...
POST /codex_sessions/:id/message

# Integrations
GET  /integrations
GET  /integrations/new
POST /integrations
GET  /integrations/github_app
GET  /integrations/github_app_callback
POST /integrations/github_app_manifest
GET  /integrations/github_app_manifest_callback
POST /integrations/:id/sync_repositories

# Code Model Profiles
POST   /code_model_profiles
PATCH  /code_model_profiles/:id
DELETE /code_model_profiles/:id
PATCH  /code_model_profiles/:id/make_default

# Repository Connections
GET|POST /repositories/...
GET|PATCH /repositories/:id/edit

# SSO Providers
GET|POST /sso_providers/...
GET|PATCH /sso_providers/:id/edit

# Audit log
GET /audit

# Members / Invitations
GET  /members
GET  /members/new
POST /members
GET  /invites/:token
POST /invites/:token/accept

# Billing
GET  /billing
POST /billing/checkout
POST /billing/portal
```

---

## 8. Services Layer

Service objects live in `app/services/` and follow the `call` class method pattern. The base `ApplicationService` class is extended where common conveniences are needed.

### 8.1 Pipelines::Runner

The core execution engine. Takes a `PipelineRun` and drives it through the frozen `pipeline_snapshot` graph. Handles:
- Node iteration via `GraphNavigator`
- Provider dispatch via `Providers::Registry`
- Manual approval flow (creates `Approval` + pauses run)
- Interactive node flow (decision / follow_up / goal_check)
- Automatic `ChangeRequest` creation when files change
- Billing metering on completion
- Audit event emission on start, completion, and failure

### 8.2 Providers::Registry

Routes an action's `provider` string to the correct provider implementation. Current routing:

| Provider string(s) | Implementation |
|---|---|
| `codex`, `codex_cloud`, `openai` | `Providers::CodexProvider` |
| `code_model`, `local_model`, `ollama`, `anthropic`, `claude` | `Providers::LocalModelProvider` |
| `manual` | handled directly in `Pipelines::Runner` |
| `local_shell` | `Runners::LocalShell` |
| anything else | returns `{"status": "planned"}` deterministic stub |

After dispatch, `Registry.validate_output!` checks the output against the action's `output_schema` using `json_schemer`.

### 8.3 Catalog::Versions

Resolves the latest semantic version from a collection of catalog records. Used when a pipeline references an action by key without pinning a version.

### 8.4 Catalog::MarkdownCodec / YamlCodec

Serialize and deserialize skill and action definitions to/from YAML (for import/export) and markdown (for human-readable export).

### 8.5 ChangeRequests::Builder

Assembles a branch and opens a Pull/Merge Request when a code-changing run step completes with `changed_files_count > 0`. Delegates to `LocalBranchPackager` or `RemoteBranchPackager` based on sandbox configuration, then calls the appropriate provider client (`github_client` / `gitlab_client`).

### 8.6 Integrations::GithubClient / GitlabClient

HTTP clients (via `httparty`) for repository sync, branch push, and PR/MR creation. GitHub App authentication is handled by `GithubAppJwt` (mints App JWTs) and `GithubAppInstallationToken` (exchanges short-lived installation tokens).

### 8.7 Events::RuleMatcher

Evaluates incoming `Event` records against active `EventRule` conditions. On match, enqueues `PipelineRunnerJob` with the matched pipeline and event as context.

### 8.8 Audit::Recorder

Writes `AuditEvent` records. Accepts workspace, user, auditable object, action string, severity, source (`app` / `runner` / `webhook`), and arbitrary metadata.

### 8.9 Billing::UsageRecorder

Called after each pipeline run completes. Calculates `automation_seconds_used` from `started_at` → `finished_at` and increments the workspace's `BillingSubscription.automation_minutes_used`.

### 8.10 SSO::Authenticator / OidcClient

OIDC authentication flow. `OidcClient` performs discovery against the `issuer` URL and handles the token exchange. `Authenticator` validates state, exchanges the code, fetches userinfo, and finds or creates the `SsoIdentity` + `User`.

---

## 9. Background Jobs

Jobs are processed by Solid Queue workers. In development they run in-process with Puma (unless `SOLID_QUEUE_IN_PUMA=false`). In production they run as a separate `job` process.

| Job | Trigger | What it does |
|---|---|---|
| `PipelineRunnerJob` | Manual run, schedule dispatch, event rule match | Calls `Pipelines::Runner.call(pipeline_run)` |
| `AgentSwarmRunnerJob` | Manual swarm run | Calls `AgentSwarms::Runner.call(swarm_run)` |
| `EventMatcherJob` | Webhook event received | Calls `Events::RuleMatcher` against the new event |
| `ScheduleDispatchJob` | Recurring job every minute | Finds due `Schedule` records and enqueues pipeline runs |
| `CodexSessionMessageJob` | User sends a Codex message | Runs the Codex SDK turn and saves the response |
| `AdminModelRequestJob` | Admin playground form | Calls the configured model profile and saves the response |

Recurring jobs are configured in `config/recurring.yml`. The only built-in schedule is:

```yaml
production:
  clear_solid_queue_finished_jobs:
    command: "SolidQueue::Job.clear_finished_in_batches(sleep_between_batches: 0.3)"
    schedule: every hour at minute 12
```

---

## 10. Frontend & UI

### 10.1 Components

UI is built with **Phlex** server-rendered components. `app/components/base.rb` is the root component class. `metric_card.rb` renders dashboard KPI cards. The `ruby_ui/` subdirectory contains RubyUI primitives.

### 10.2 Stimulus Controllers

| Controller | Purpose |
|---|---|
| `pipeline_graph_controller` | Visual pipeline canvas — drag nodes, connect edges |
| `run_chat_controller` | Live run chat polling and message submission |
| `markdown_editor_controller` | Markdown textarea with preview |
| `side_panel_controller` | Collapsible side panel |
| `theme_controller` | Persists dark/light/system theme preference |

### 10.3 Styling

Tailwind CSS v4 via `tailwindcss-rails`. Entry point: `app/assets/tailwind/application.css`. Compiled output lands in `app/assets/builds/tailwind.css`. Dark mode is default; light mode is supported via `tailwind_merge` for conflict-free class composition in Phlex components.

### 10.4 Turbo

Turbo Drive accelerates navigation. Turbo Frames and Turbo Streams are used for live run chat updates and run status polling without full-page reloads.

---

## 11. Integrations

### 11.1 GitHub

Two connection modes:

**GitHub App (recommended):** Create a private GitHub App from `Settings → Integrations → Create GitHub App`. xmode sends GitHub a manifest, receives back the app credentials, stores the private key in encrypted `integration_accounts.token_ciphertext`, and guides the user through installing the app on repositories. Subsequent operations (repository sync, branch push, PR creation) use short-lived installation tokens.

For centrally managed deployments, set env vars:
- `XMODE_GITHUB_APP_ID`
- `XMODE_GITHUB_APP_SLUG`
- `XMODE_GITHUB_APP_PRIVATE_KEY` (raw PEM or escaped newlines)
- Optionally `XMODE_GITHUB_APP_PRIVATE_KEY_PATH`

**Manual token fallback:** Store a personal access token through the integration form. Token is encrypted at rest with ActiveRecord Encryption.

Required GitHub App permissions: repository metadata, contents (read/write), pull requests (write).

### 11.2 GitLab

Connect via personal or project access token stored in encrypted `integration_accounts.token_ciphertext`. `GitlabClient` handles repository sync and MR creation.

### 11.3 Webhooks / Event Intake

Signed webhooks arrive at `POST /webhooks/events/:workspace_slug/:source`. The signature header `X-Xmode-Signature: sha256={hmac_hex}` is verified against the workspace's `webhook_secret` using HMAC-SHA256 over the raw JSON body.

### 11.4 Code Model Profiles

`CodeModelProfile` stores custom LLM endpoint configurations per workspace:
- `provider` — e.g. `openai`, `anthropic`, `ollama`
- `model` — model name
- `base_url` — API base URL
- `api_key_ciphertext` — encrypted API key
- `temperature`, `max_tokens`, `context_window`
- `default_profile` — workspace default

Admin playground (`/admin/qwen`) lets admins test a profile with a free-form prompt before routing it to automation.

### 11.5 Stripe

Billing is scaffolded via `stripe` gem. `Billing::StripeCheckout` creates a hosted checkout session; `Billing::StripePortal` creates a billing portal link. Stripe webhooks arrive at `POST /stripe/webhooks` and are handled by `StripeWebhooksController`.

---

## 12. Authentication & SSO

### 12.1 Email + Password

`User` uses Rails `has_secure_password` backed by `bcrypt`. Sessions are stored server-side in the default Rails cookie session.

### 12.2 Password Reset

Token-based flow via `PasswordResetsController`. A one-time `password_reset_token` is stored on the user record with `password_reset_sent_at`.

### 12.3 Demo Login

`POST /demo/:workspace` creates a demo session for the named workspace's demo user. Used by the Planet Express demo.

### 12.4 OIDC SSO

Workspaces can configure one or more `SsoProvider` records via `Settings → SSO`. The OIDC flow:

1. User visits `/sso/start` and selects a provider.
2. `SsoSessionsController#start` redirects to the provider's `authorization_endpoint` with a CSRF state parameter.
3. Provider redirects back to `/sso/callback/:provider_id`.
4. `SsoSessionsController#callback` calls `Sso::Authenticator`, which:
   - Validates the state parameter.
   - Calls `Sso::OidcClient` to exchange the code for tokens.
   - Fetches userinfo.
   - Finds or creates a `SsoIdentity` + `User`.
   - Applies `allow_signups`, `email_domain`, and `default_membership_role` policy.

Provider settings: `issuer`, `authorization_endpoint`, `token_endpoint`, `userinfo_endpoint`, `client_id`, `client_secret_ciphertext` (encrypted), `scopes` (default: `openid email profile`), `email_domain`, `allow_signups`, `default_membership_role`.

### 12.5 Invitations

Workspace members can invite users via email. `Invitations::Accepter` handles token validation and membership creation on acceptance.

---

## 13. Billing

Plans: **community**, **team**, **enterprise**.

`BillingSubscription` stores the plan, status, Stripe subscription ID, seat count, and `automation_minutes_used`. Usage is incremented via `Billing::UsageRecorder` after each pipeline run completes, calculated from `started_at` / `finished_at`.

For hosted SaaS: `POST /billing/checkout` → Stripe Checkout → Stripe webhook → subscription activated. `POST /billing/portal` → Stripe Customer Portal for self-serve management.

---

## 14. Event System

### 14.1 Inbound Events

Events arrive via the webhook endpoint or are created manually. Each event stores:
- `source` — originating system (e.g. `delivery-api`)
- `event_type` — normalized type string (e.g. `bug.reported`)
- `title`, `severity` (info / warning / error / critical)
- `payload` — raw JSON
- `normalized` — extracted fields for rule matching

### 14.2 Event Rules

`EventRule` records define conditions that auto-trigger a pipeline. Conditions are evaluated against the normalized event fields by `Events::RuleMatcher`. Available normalized fields: `type`, `event_type`, `title`, `severity`, `repository`, `branch`, `service`, `environment`, `release`, `fingerprint`, `language`, `runtime`, `message`.

When a rule matches, `EventMatcherJob` enqueues a `PipelineRunnerJob` with the pipeline and event as input context.

### 14.3 Schedules

`Schedule` records can be one-off (`kind: once_off`, `run_at` timestamp) or recurring (`kind: recurring`, `cron` expression). `ScheduleDispatchJob` runs on a recurring basis, finds due schedules, and enqueues the target pipeline.

---

## 15. Security Model

- **Workspace isolation** — every query is scoped to the current workspace. Records cannot leak across tenants.
- **Role-based access** — `owner`, `admin`, `member`, `viewer` roles with fine-grained permission checks for sensitive operations.
- **Automation permissions** — running shell actions, opening Change Requests, and managing integrations are permission-gated separately from role.
- **Sandbox isolation** — code-changing actions run in isolated worktrees and Docker containers, not in the host process.
- **Run snapshots** — each `PipelineRun` freezes the complete pipeline and action definitions at start time. Catalog edits cannot retroactively change what ran.
- **Change Requests for all code changes** — any step producing `changed_files_count > 0` automatically triggers `ChangeRequests::Builder`.
- **Encrypted secrets** — provider tokens, API keys, and SSO client secrets are stored with ActiveRecord Encryption (requires `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY`, `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT`).
- **Webhook signatures** — inbound event payloads are verified with HMAC-SHA256 against the workspace webhook secret.
- **OIDC SSO** — state parameter validation, internal return-path enforcement, configurable email-domain restrictions, and configurable auto-join roles.
- **Security headers** — enforced Content Security Policy, restricted frame ancestors, referrer policy, and browser permissions policy.
- **Brakeman** — Rails static security analysis runs in CI on every PR.

---

## 16. CI / CD Pipeline

`.github/workflows/ci.yml` runs four jobs in parallel on every pull request and every push to `main`:

| Job | What it runs |
|---|---|
| `scan_ruby` | `bin/brakeman --no-pager` — static security analysis |
| `scan_js` | `bin/importmap audit` — JavaScript dependency security scan |
| `lint` | `bin/rubocop -f github` — code style enforcement |
| `test` | `bin/rails db:test:prepare spec` — RSpec suite |

Failed system tests upload screenshots as CI artifacts for debugging.

---

## 17. Deployment (Kamal)

Production runs on Oracle Linux (ARM64). Kamal config lives in `config/deploy.yml`.

### Production shape

| Process | Command | Role |
|---|---|---|
| `web` | `./bin/thrust ./bin/rails server` | HTTP traffic via Thruster → Puma |
| `job` | `bin/jobs` | Solid Queue workers |

The `job` process mounts `/var/run/docker.sock` so it can start Docker-based sandbox sessions.

### Accessories (side services)

- **PostgreSQL** — persisted data store
- **Ollama** (optional) — private local model serving

### Persistent volumes

- `/rails/storage` — run artifacts and Codex working directories
- `/home/rails/.codex` — Codex CLI authentication state

### Key production env vars (non-secret)

```
RAILS_ENV=production
APPLICATION_HOST=app.xmode.m9sh.com
APP_BASE_URL=https://app.xmode.m9sh.com
LANDING_BASE_URL=https://xmode.m9sh.com
FORCE_SSL=true
SOLID_QUEUE_IN_PUMA=false
WEB_CONCURRENCY=2
RAILS_MAX_THREADS=5
DEMO_PLANET_EXPRESS=1
LOCAL_MODEL_RUNTIME=ollama
LOCAL_MODEL_BASE_URL=http://xmode-ollama:11434
LOCAL_MODEL_NAME=qwen3-coder:30b
LOCAL_MODEL_FAST_NAME=qwen2.5-coder:1.5b
CODEX_SDK_RUNTIME=docker_cli
CODEX_CLI_MODEL=gpt-5.5
CODEX_DOCKER_CPUS=2
CODEX_DOCKER_MEMORY=4g
```

### Deploy steps

```sh
# First deploy
kamal setup
kamal deploy

# Subsequent deploys
kamal deploy

# Run database migrations
kamal app exec 'bin/rails db:migrate'
```

### Health check

`GET /up` — returns 200 if the app boots without exceptions. Used by Kamal and load balancer health checks.

---

## 18. Local Development Setup

### Prerequisites

- [mise](https://mise.jdx.dev/) (or rbenv / rvm) with Ruby 3.4.6
- Docker (for sandbox session execution)
- SQLite (bundled in Dockerfile; available on macOS by default)

### Step 1 — Install dependencies

```sh
mise exec -- bundle install
```

### Step 2 — Set up the database

```sh
mise exec -- bin/rails db:setup
```

This runs `db:create`, `db:schema:load`, and `db:seed`. Seeds create:

- An admin user: `admin@xmode.local` / `password123` (override with `ADMIN_EMAIL`, `ADMIN_PASSWORD`)
- A Planet Express demo workspace with `bender.demo@xmode.local` / `password123` (disable with `DEMO_PLANET_EXPRESS=0`)

### Step 3 — Start the server

```sh
mise exec -- bin/dev
```

`Procfile.dev` starts both the Rails server (port 3000) and the Tailwind CSS watcher.

### Optional: Configure a real AI provider

For live Codex/OpenAI calls, set `OPENAI_API_KEY` and configure an action's runtime with `"mode": "live"`. Without this, provider calls return deterministic stub output.

For a local Ollama model:
```sh
ollama pull qwen2.5:0.5b
# then in .env or shell:
LOCAL_MODEL_RUNTIME=ollama
LOCAL_MODEL_BASE_URL=http://localhost:11434
LOCAL_MODEL_NAME=qwen2.5:0.5b
```

### ActiveRecord Encryption

For saving real tokens (GitLab, GitHub PAT), generate encryption keys:

```sh
bin/rails db:encryption:init
```

Add the three output keys to `config/credentials.yml.enc` via `bin/rails credentials:edit`, or set the env vars:
```
ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY
ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY
ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT
```

### Test suite

```sh
mise exec -- bin/rails db:test:prepare spec
```

Screenshots from failed system tests land in `tmp/screenshots/`.

---

## 19. Environment Variables Reference

| Variable | Default | Description |
|---|---|---|
| `RAILS_MASTER_KEY` | — | Decrypts `config/credentials.yml.enc` |
| `ADMIN_EMAIL` | `admin@xmode.local` | Seeded admin user email |
| `ADMIN_PASSWORD` | `password123` | Seeded admin password |
| `DEMO_PLANET_EXPRESS` | `1` | Set to `0` to skip demo workspace seed |
| `DEMO_BENDER_EMAIL` | `bender.demo@xmode.local` | Demo user email |
| `DEMO_BENDER_PASSWORD` | `password123` | Demo user password |
| `APP_BASE_URL` | — | Canonical app URL (used in webhook URLs, email links) |
| `LANDING_BASE_URL` | — | Marketing site URL for product/pricing redirects |
| `FORCE_SSL` | `false` | Enable HTTPS redirect in production |
| `APPLICATION_HOST` | — | Hostname for cookie and CORS |
| `WEB_CONCURRENCY` | `2` | Puma worker count |
| `RAILS_MAX_THREADS` | `5` | Puma thread count |
| `SOLID_QUEUE_IN_PUMA` | `true` (dev) | Run queue workers inside Puma |
| `OPENAI_API_KEY` | — | Enables live Codex/OpenAI provider calls |
| `LOCAL_MODEL_RUNTIME` | `ollama` | Local model runtime backend |
| `LOCAL_MODEL_BASE_URL` | `http://xmode-ollama:11434` | Ollama API base URL |
| `LOCAL_MODEL_NAME` | `qwen2.5:0.5b` | Default local model |
| `LOCAL_MODEL_FAST_NAME` | — | Faster/smaller model for quick tasks |
| `LOCAL_MODEL_TIMEOUT_SECONDS` | `120` | Local model request timeout |
| `CODEX_HOME` | `/home/rails/.codex` | Codex CLI auth state directory |
| `CODEX_SDK_RUNTIME` | — | `docker_cli` for Docker-based execution |
| `CODEX_CLI_MODEL` | `gpt-5.5` | Model for Codex CLI sessions |
| `CODEX_CLOUD_MODEL` | `codex-cloud` | Model for Codex Cloud sessions |
| `CODEX_WORKING_DIRECTORY` | `/rails/storage/codex_sessions` | Working dir for Codex sessions |
| `CODEX_SDK_TIMEOUT_SECONDS` | `1800` | Codex session timeout |
| `CODEX_DOCKER_IMAGE` | — | Docker image for Codex containers |
| `CODEX_DOCKER_STORAGE_VOLUME` | — | Volume name for persistent Codex storage |
| `CODEX_DOCKER_AUTH_VOLUME` | — | Volume name for Codex auth state |
| `CODEX_DOCKER_CPUS` | `2` | CPU limit for Codex containers |
| `CODEX_DOCKER_MEMORY` | `4g` | Memory limit for Codex containers |
| `CODEX_DOCKER_PIDS_LIMIT` | `512` | PID limit for Codex containers |
| `XMODE_GITHUB_APP_ID` | — | GitHub App ID for centralized installs |
| `XMODE_GITHUB_APP_SLUG` | — | GitHub App slug |
| `XMODE_GITHUB_APP_PRIVATE_KEY` | — | GitHub App PEM private key |
| `XMODE_GITHUB_APP_PRIVATE_KEY_PATH` | — | Path to GitHub App PEM file |
| `STRIPE_API_KEY` | — | Stripe secret key |
| `STRIPE_WEBHOOK_SECRET` | — | Stripe webhook signing secret |
| `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY` | — | Encryption primary key |
| `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY` | — | Deterministic encryption key |
| `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` | — | Encryption key derivation salt |
| `POSTGRES_HOST` | — | PostgreSQL host (production) |
| `POSTGRES_USER` | — | PostgreSQL user |
| `POSTGRES_PASSWORD` | — | PostgreSQL password |

---

## 20. Skill Authoring Guide

A skill is a reusable team playbook. Think of it as a team contract for a capability, not as an executable. Actions are the executables.

### Required fields

| Field | Description |
|---|---|
| `key` | Unique slug, e.g. `software-implementation` |
| `version` | Semantic version, e.g. `1.0.0` |
| `name` | Human name |
| `category` | Organizational category |
| `instructions` | Complete operating instructions for any agent using this skill |
| `objective_template` | Template for the action's objective, e.g. `Implement {{issue}} in {{project}}.` |
| `plan_template` | Fallback plan when the objective is missing or unclear |
| `input_schema` | JSON Schema describing expected inputs |
| `output_schema` | JSON Schema describing expected outputs |
| `best_practices` | Array of short operational rules shown inside run context |

### Versioning rules

- Use semantic versions (`1.0.0`, `1.1.0`, `2.0.0`).
- **Never mutate** an existing version. Release a new version instead.
- Actions reference skills as `skill-key@version` or by key (resolves to latest).
- The `Catalog::Versions` service picks the latest semantic version when no version is pinned.

### Import / Export

Skills can be exported as YAML from the skill detail page (`GET /skills/:id/export`) and imported via `POST /skills/import`. The YAML codec preserves all fields including schemas and best practices.

---

## 21. Action Authoring Guide

Actions are the executable primitives that pipelines invoke.

### Required fields

| Field | Description |
|---|---|
| `key` | Unique slug, e.g. `implement-issue` |
| `version` | Semantic version |
| `name` | Human name |
| `category` | One of: `planning`, `coding`, `verification`, `review`, `release`, `incident`, `maintenance`, `manual` |
| `provider` | Execution backend (see table below) |
| `skill_definition_id` | The linked skill (recommended) |
| `objective_template` | Required when `requires_objective: true` (default) |
| `plan_template` | Fallback plan when objective is unclear |
| `execution_guidance` | Specific guidance for this action's execution context |
| `best_practices` | Short operational rules |
| `input_schema` | JSON Schema |
| `output_schema` | JSON Schema — validated by `Providers::Registry` after every run |
| `permissions` | Required permission tokens |
| `timeout_seconds` | Default 600 |
| `runtime_config` | Provider-specific config JSON |

### Provider reference

| Provider | When to use |
|---|---|
| `manual` | Human approval step |
| `local_shell` | Shell command in an isolated worktree |
| `codex` / `codex_cloud` | OpenAI Codex CLI or Codex Cloud |
| `openai` | OpenAI Responses API |
| `code_model` | Workspace's default `CodeModelProfile` |
| `local_model` / `ollama` | Ollama-compatible local model |
| `anthropic` / `claude` | Anthropic Claude |
| `github_actions` | Trigger a GitHub Actions workflow |
| `gitlab_ci` | Trigger a GitLab CI pipeline |
| `mcp` | MCP tool call |

### Objective resolution

When `requires_objective: true` (default):

1. If `input_context["objective"]` is present and non-trivial → use it.
2. Otherwise, render `objective_template` with placeholders `{{action}}`, `{{skill}}`, `{{issue}}`, `{{issue_title}}`, `{{project}}`, `{{run}}`.
3. If still blank → fall back to a generic objective string.

When `plan_required_when_objective_unclear: true` and the objective is fewer than 4 words:
1. Render `plan_template` (or the linked skill's `plan_template`).
2. Inject it into `input_context["plan"]`.

### Code-changing actions

Any action producing `changed_files_count > 0` in its output JSON triggers automatic `ChangeRequest` creation. Always scope code-changing work to a branch, and always close a Change Request rather than pushing directly to the default branch.

---

## 22. Pipeline Authoring Guide

Pipelines compose actions into a directed graph.

### Graph structure

A pipeline's `graph` JSON has two keys:

```json
{
  "nodes": [ ... ],
  "edges": [ ... ]
}
```

**Action node:**
```json
{
  "id": "node-1",
  "type": "action",
  "label": "Implement Story",
  "action_key": "implement-issue",
  "action_version": "1.0.0"
}
```

**Decision node:**
```json
{
  "id": "node-2",
  "type": "decision",
  "question": "Should we proceed with the implementation plan?",
  "choices": [
    { "key": "approve", "label": "Approve" },
    { "key": "revise", "label": "Request changes" },
    { "key": "cancel", "label": "Cancel" }
  ]
}
```

**Follow-up node:**
```json
{
  "id": "node-3",
  "type": "follow_up",
  "question": "What specific acceptance criteria should the agent target?",
  "required": true
}
```

**Goal check node:**
```json
{
  "id": "node-4",
  "type": "goal_check",
  "question": "Are all acceptance criteria met?",
  "checks": ["All tests pass", "No high-severity security findings", "Change Request opened"]
}
```

**Edge:**
```json
{
  "id": "edge-1",
  "from": "node-1",
  "to": "node-4",
  "condition": "success"
}
```

Edge conditions: `success`, `failed`, `approved`, `rejected`, or custom output-value expressions.

### Interactive flow

When a `decision`, `follow_up`, or `goal_check` node is reached, the pipeline pauses (`waiting_for_input`). A `RunMessage` is posted to the run chat. Users reply through the run chat UI. The `RunMessagesController` saves the answer to the step's `output_json` and calls `pipeline_run.resume` which re-enqueues `PipelineRunnerJob` with a `resume_node_id` pointing past the interactive node.

### Required context

Declare what the pipeline needs:

```json
{
  "objective": "required",
  "plan": "optional",
  "repository": "required",
  "issue": "optional"
}
```

### Triggers

```json
[
  { "type": "manual" },
  { "type": "event_rule", "event_rule_id": 42 },
  { "type": "schedule", "cron": "0 9 * * 1" }
]
```

### Visual builder

Use the pipeline canvas (`pipeline_graph_controller`) to add action nodes and connect them. The Stimulus controller renders the graph and sends node/edge updates back to the form.

---

## 23. Event SDK Integration

Applications send signed events to the xmode Event Inbox using the official SDKs at `https://github.com/m9rc1n/xmode-events`.

### Endpoint

```
POST {APP_BASE_URL}/webhooks/events/{workspace_slug}/{source}
Content-Type: application/json
X-Xmode-Signature: sha256={hmac_sha256_hex_of_body}
```

The HMAC key is the workspace webhook secret from `Settings → Integrations → Signed webhook intake`.

### Event payload shape

```json
{
  "type": "bug.reported",
  "title": "Checkout failed",
  "severity": "error",
  "message": "Checkout failed on order_id ord_123",
  "service": "checkout-api",
  "environment": "production",
  "release": "2026.06.02",
  "fingerprint": "checkout-timeout",
  "repository": "acme/checkout",
  "branch": "main",
  "tags": { "region": "iad" },
  "context": { "order_id": "ord_123" }
}
```

### Node.js

```js
import { XmodeEventsClient } from "@xmode/events";

const xmode = new XmodeEventsClient({
  endpoint: process.env.XMODE_EVENTS_ENDPOINT,
  secret: process.env.XMODE_EVENTS_SECRET,
  source: "checkout-api"
});

await xmode.captureBug("Checkout failed", { service: "checkout-api", environment: "production" });
await xmode.captureWarning("Queue depth high", { service: "checkout-api" });
```

### Python

```python
from xmode_events import XmodeEventsClient

xmode = XmodeEventsClient(
    endpoint=os.environ["XMODE_EVENTS_ENDPOINT"],
    secret=os.environ["XMODE_EVENTS_SECRET"],
    source="checkout-api"
)
xmode.capture_bug("Checkout failed", service="checkout-api", environment="production")
```

### Ruby

```ruby
xmode = Xmode::Events::Client.new(
  endpoint: ENV.fetch("XMODE_EVENTS_ENDPOINT"),
  secret:   ENV.fetch("XMODE_EVENTS_SECRET"),
  source:   "checkout-api"
)
xmode.capture_bug("Checkout failed", service: "checkout-api", environment: "production")
```

### Environment variables

| Variable | Description |
|---|---|
| `XMODE_EVENTS_ENDPOINT` | Full endpoint URL including workspace slug and source |
| `XMODE_EVENTS_SECRET` | Workspace webhook secret |
| `XMODE_EVENTS_SOURCE` | Default source label |

---

## 24. Backup & Restore

### What to back up

1. **PostgreSQL database** — full pg_dump on a schedule.
2. **`/rails/storage`** — run artifacts, Codex working directories, ActiveStorage files.
3. **`.kamal/secrets`** — all secret values (keep in a password manager).
4. **Provider app credentials** — GitHub App private key, Stripe keys.

### Restore procedure

1. Restore the PostgreSQL database from the dump.
2. Restore `/rails/storage` to the same path.
3. Recreate all secrets in `.kamal/secrets` and your deployment environment.
4. Deploy the same or a newer xmode image with `kamal deploy`.
5. Run `bin/rails db:prepare` to apply any pending migrations.

---

## 25. Contributing

### Development loop

```sh
# Run tests
mise exec -- bin/rails db:test:prepare spec

# Check autoload paths
mise exec -- bin/rails zeitwerk:check

# Lint
mise exec -- bin/rubocop

# Security scan
mise exec -- bin/brakeman --no-pager
```

### Architecture rules

1. **Code-changing automation must create a branch and a Change Request.** Never commit directly to the default branch from a pipeline run.
2. **Pipeline runs must snapshot action and pipeline definitions.** The `pipeline_snapshot` and `action_snapshot` fields must reflect the exact definitions that ran, not the current catalog state.
3. **Actions must define JSON Schema input and output contracts.** `Providers::Registry` validates output against the output schema after every provider call.
4. **Shell execution must be permission-gated and isolated.** `local_shell` provider actions require explicit permission and must run in a worktree or container, not in the host Rails process.
5. **Workspace isolation is non-negotiable.** Every query against a tenant resource must scope by `workspace_id`. No cross-tenant data must ever be accessible.
6. **Keep changes scoped and add tests for:** permissions, schema validation, runner behavior, and integration boundaries.

### Open Source Boundary

This repository (`powered`) is the AGPL-3.0 xmode application. The commercial landing site is intentionally separate and private. The `LANDING_BASE_URL` env var links the two.

---

*This documentation was generated from the xmode source code and inline planning documents. Last updated: June 2026.*
