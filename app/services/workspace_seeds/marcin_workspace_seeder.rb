require "pathname"

module WorkspaceSeeds
  class MarcinWorkspaceSeeder
    DEFAULT_EMAIL = "marcin@xmode.local".freeze
    DEFAULT_PASSWORD = "password123".freeze
    DEFAULT_WORKSPACE_NAME = "Ideal Matter".freeze
    DEFAULT_WORKSPACE_SLUG = "ideal-matter".freeze
    LEGACY_WORKSPACE_SLUGS = [ "marcin-lab" ].freeze
    TEAM_NAME = "Ideal Matter".freeze
    TEAM_KEY = "ideal-matter".freeze
    LEGACY_TEAM_KEYS = [ "lab" ].freeze
    DEFAULT_PROJECT_ROOT = "/Users/marcin/Projects/veas".freeze
    DEFAULT_ANCHOR_REPO = "/Users/marcin/Projects/universe/veas".freeze

    PROJECTS = [
      {
        key: "veas-career-platform",
        title: "Veas Career Platform",
        path: :anchor_repo,
        status: "active",
        language: "ruby",
        framework: "rails",
        focus: "Rails 8 career, documents, pursue, hiring, and remote MCP product.",
        stack: "Rails 8, local engines, Hotwire, Tailwind, Doorkeeper, fast-mcp, Stripe, Kamal.",
        next_step: "Keep the release checklist, MCP submission evidence, and product surfaces ready for production work."
      },
      {
        key: "hotcdn",
        title: "HotCDN Rails Components",
        relative_path: "hotcdn",
        status: "active",
        language: "ruby",
        framework: "rails",
        focus: "Rails-native component library for polished app interfaces.",
        stack: "Rails, ViewComponent, Hotwire, Tailwind v4, npm packaging.",
        next_step: "Package reusable components with examples, tests, and release notes."
      },
      {
        key: "m9sh-platform",
        title: "M9SH Project Platform",
        relative_path: "m9sh",
        status: "active",
        language: "typescript",
        framework: "nextjs",
        focus: "Project management platform with AI automation and real-time collaboration.",
        stack: "Next.js, TypeScript, Supabase, MCP integrations.",
        next_step: "Map useful product-management and automation ideas into the current xmode backlog."
      },
      {
        key: "pine-ide",
        title: "PineScript Support Pro",
        relative_path: "pine",
        status: "planned",
        language: "kotlin",
        framework: "intellij",
        focus: "IntelliJ IDEA plugin for Pine Script authoring, analysis, and TradingView workflows.",
        stack: "JetBrains Platform, Pine Script v6, strategy analysis tooling.",
        next_step: "Inventory parser, completion, and TradingView integration surfaces before active development."
      },
      {
        key: "pose-analysis",
        title: "Gym Pose Analysis",
        relative_path: "pose",
        status: "planned",
        language: "python",
        framework: "computer-vision",
        focus: "Computer-vision coaching feedback for gym and tennis movement.",
        stack: "Python, YOLOv8, MediaPipe, pose metrics.",
        next_step: "Define repeatable analysis fixtures and a feedback-quality benchmark."
      },
      {
        key: "probs-sports-ai",
        title: "Sports Prediction AI",
        relative_path: "probs",
        status: "active",
        language: "python",
        framework: "simulation",
        focus: "NBA and tennis prediction, simulation, and self-learning analysis.",
        stack: "Python, sports data ingestion, model evaluation, tournament simulation.",
        next_step: "Separate data freshness, simulation quality, and model-evaluation backlogs."
      },
      {
        key: "pt-rails",
        title: "PT Rails Lab",
        relative_path: "pt",
        status: "planned",
        language: "ruby",
        framework: "rails",
        focus: "Rails application workspace that needs product inventory before prioritization.",
        stack: "Rails, app-local seeds, standard Rails delivery flow.",
        next_step: "Clarify the user-facing product shape and keep only the viable Rails surface."
      },
      {
        key: "sports-viz",
        title: "Sports Visualization Platform",
        relative_path: "sports-viz",
        status: "active",
        language: "javascript",
        framework: "express",
        focus: "Live sports scores, standings, and visual dashboards.",
        stack: "Node, Express, HTMX, Alpine, Tailwind, PWA.",
        next_step: "Connect live-data reliability work to user-facing visualization checks."
      },
      {
        key: "playwright-tester",
        title: "Playwright Test Generator",
        relative_path: "tester",
        status: "active",
        language: "typescript",
        framework: "playwright",
        focus: "Browser exploration tool that generates Playwright suites.",
        stack: "TypeScript, Playwright, page crawling, test generation.",
        next_step: "Use it as a reusable acceptance-test generator for local product surfaces."
      },
      {
        key: "trading-bot-cli",
        title: "Trading Bot CLI",
        relative_path: "trader",
        status: "planned",
        language: "python",
        framework: "cli",
        focus: "Robinhood trading bot with strategies, backtesting, monitoring, and risk controls.",
        stack: "Python, CLI automation, trading APIs, backtesting.",
        next_step: "Fence risk controls, dry-run mode, and audit logs before any live automation."
      },
      {
        key: "veas-cli",
        title: "Veas CLI",
        relative_path: "veas-cli",
        status: "active",
        language: "typescript",
        framework: "cli",
        focus: "Universal CLI for knowledge and project tooling with MCP integration.",
        stack: "TypeScript, CLI commands, MCP clients, project knowledge workflows.",
        next_step: "Align CLI commands with the Veas Protocol and xmode automation actions."
      },
      {
        key: "veas-protocol",
        title: "Veas Protocol",
        relative_path: "veas-protocol",
        status: "active",
        language: "typescript",
        framework: "protocol",
        focus: "Shared protocol for knowledge and project-management tools.",
        stack: "TypeScript, MCP-compatible schemas, package distribution.",
        next_step: "Treat protocol schema changes as versioned compatibility work."
      },
      {
        key: "shadcn-native",
        title: "Shadcn Native",
        relative_path: "n9sh/shadcn-native",
        status: "planned",
        language: "typescript",
        framework: "react-native",
        focus: "React Native component library inspired by shadcn/ui.",
        stack: "React Native, TypeScript, component-library packaging.",
        next_step: "Decide whether this should share design primitives with HotCDN."
      },
      {
        key: "tennis-tournament-ui",
        title: "Tennis Tournament UI",
        relative_path: "probs/tennis-tournament-ui",
        status: "planned",
        language: "typescript",
        framework: "react",
        focus: "React interface for tennis tournament simulation workflows.",
        stack: "React, TypeScript, tournament simulation UI.",
        next_step: "Link simulation outputs to inspectable tournament brackets and test fixtures."
      },
      {
        key: "figma-cad",
        title: "Figma CAD",
        relative_path: "solidworks/figma-cad",
        status: "planned",
        language: "typescript",
        framework: "threejs",
        focus: "Collaborative 3D CAD experience for browser-based modeling.",
        stack: "Next.js, Three.js, WebGL, collaborative editing.",
        next_step: "Protect the core 3D scene with screenshot and canvas-render smoke checks."
      },
      {
        key: "football-tracker",
        title: "Football Tracker",
        relative_path: "tracker/football_tracker",
        status: "planned",
        language: "python",
        framework: "computer-vision",
        focus: "Football video analysis and event tracking.",
        stack: "Python, video processing, event detection.",
        next_step: "Create a small labeled-video fixture set before model or UI expansion."
      },
      {
        key: "stock-trader-rails",
        title: "Stock Trader Rails",
        relative_path: "trr/stock_trader",
        status: "planned",
        language: "ruby",
        framework: "rails",
        focus: "Rails trading application workspace that needs risk and product scoping.",
        stack: "Rails, trading workflows, app-local delivery.",
        next_step: "Separate portfolio-inspection features from any order-execution automation."
      }
    ].freeze

    ISSUES = [
      {
        identifier: "IM-1",
        project_key: "veas-career-platform",
        title: "Keep Veas release and MCP evidence current",
        status: "In Progress",
        priority: "high",
        label: "automation",
        outcome: "Veas production work should always have a current release checklist, MCP capability notes, and smoke-test evidence."
      },
      {
        identifier: "IM-2",
        project_key: "veas-career-platform",
        title: "Tighten Veas product surface around career and hiring workflows",
        status: "Todo",
        priority: "high",
        label: "feature",
        outcome: "Reduce scattered product copy and make the primary career, documents, pursue, hiring, and MCP surfaces easier to understand."
      },
      {
        identifier: "IM-3",
        project_key: "hotcdn",
        title: "Publish component library quality pass",
        status: "Todo",
        priority: "medium",
        label: "feature",
        outcome: "HotCDN should have examples, visual checks, and a package-ready component inventory."
      },
      {
        identifier: "IM-4",
        project_key: "m9sh-platform",
        title: "Extract reusable platform ideas into xmode backlog",
        status: "Backlog",
        priority: "medium",
        label: "maintenance",
        outcome: "Useful project-management, AI automation, and collaboration patterns should be captured without reviving stale product scope."
      },
      {
        identifier: "IM-5",
        project_key: "veas-protocol",
        title: "Version protocol schemas for CLI and MCP consumers",
        status: "Todo",
        priority: "high",
        label: "automation",
        outcome: "Schema changes should be explicit, compatible, and connected to CLI release notes."
      },
      {
        identifier: "IM-6",
        project_key: "veas-cli",
        title: "Align CLI commands with protocol actions",
        status: "Todo",
        priority: "medium",
        label: "feature",
        outcome: "The CLI should expose the same project and knowledge operations that the protocol guarantees."
      },
      {
        identifier: "IM-7",
        project_key: "playwright-tester",
        title: "Use generated Playwright suites for product acceptance checks",
        status: "Backlog",
        priority: "medium",
        label: "automation",
        outcome: "Browser-generated tests should become reusable checks for Veas and xmode frontend surfaces."
      },
      {
        identifier: "IM-8",
        project_key: "probs-sports-ai",
        title: "Split sports prediction work into data, simulation, and evaluation tracks",
        status: "Backlog",
        priority: "medium",
        label: "maintenance",
        outcome: "Prediction quality should be easier to reason about by separating source freshness from simulation and model performance."
      },
      {
        identifier: "IM-9",
        project_key: "sports-viz",
        title: "Add live-data reliability checks for sports dashboards",
        status: "Backlog",
        priority: "medium",
        label: "bug",
        outcome: "Sports visualization pages should show clear stale-data and API-failure states."
      },
      {
        identifier: "IM-10",
        project_key: "pose-analysis",
        title: "Create labeled motion fixtures for pose feedback",
        status: "Backlog",
        priority: "low",
        label: "feature",
        outcome: "Pose analysis work should have repeatable sample videos and measurable feedback quality."
      },
      {
        identifier: "IM-11",
        project_key: "trading-bot-cli",
        title: "Fence live trading automation behind dry-run evidence",
        status: "Backlog",
        priority: "urgent",
        label: "automation",
        outcome: "Trading automation should require dry-run logs, risk limits, and explicit operator approval before any live path."
      },
      {
        identifier: "IM-12",
        project_key: "figma-cad",
        title: "Add visual smoke checks for the 3D CAD scene",
        status: "Backlog",
        priority: "low",
        label: "feature",
        outcome: "The primary Three.js canvas should have nonblank screenshot checks before UI expansion."
      }
    ].freeze

    def self.call(project_root: nil, anchor_repo: nil)
      new(project_root: project_root, anchor_repo: anchor_repo).call
    end

    attr_reader :project_root, :anchor_repo, :user, :workspace

    def initialize(project_root: nil, anchor_repo: nil)
      @project_root = Pathname.new(project_root || ENV.fetch("MARCIN_PROJECT_ROOT", DEFAULT_PROJECT_ROOT)).expand_path
      @anchor_repo = Pathname.new(anchor_repo || ENV.fetch("MARCIN_VEAS_REPO", DEFAULT_ANCHOR_REPO)).expand_path
    end

    def call
      ApplicationRecord.transaction do
        seed_user!
        seed_workspace!
        seed_membership!
        seed_defaults!
        seed_code_model_profile!
        seed_projects!
        seed_repository_connections!
        seed_execution_environments!
        seed_billing!
        seed_cycle!
        seed_issues!
        seed_objectives!
        seed_schedule!
        seed_swarm_run!
      end

      self
    end

    private

    def seed_user!
      @user = User.find_or_initialize_by(email: owner_email)
      user.name = owner_name
      user.theme_preference = "dark"
      if user.password_digest.blank?
        user.password = owner_password
        user.password_confirmation = owner_password
      end
      user.save!
    end

    def seed_workspace!
      @workspace = Workspace.find_by(slug: workspace_slug) ||
        Workspace.where(slug: LEGACY_WORKSPACE_SLUGS).first ||
        Workspace.new
      workspace.name = workspace_name
      workspace.slug = workspace_slug
      workspace.billing_plan = "team"
      workspace.demo = false
      workspace.save!
    end

    def seed_membership!
      team = workspace.teams.find_by(key: TEAM_KEY) ||
        workspace.teams.where(key: LEGACY_TEAM_KEYS).first ||
        workspace.teams.build
      team.key = TEAM_KEY
      team.name = TEAM_NAME
      team.save!

      workspace.memberships.find_or_initialize_by(user: user, team: primary_team).tap do |membership|
        membership.role = "owner"
        membership.save!
      end
    end

    def seed_defaults!
      WorkspaceDefaults.seed!(workspace)

      WorkspaceDefaults::ISSUE_STATUSES.each_with_index do |(name, category), index|
        primary_team.issue_statuses.find_or_create_by!(name: name) do |status|
          status.workspace = workspace
          status.category = category
          status.position = index
        end
      end

      WorkspaceDefaults::SAVED_VIEWS.each do |name, key, type|
        workspace.saved_views.find_or_create_by!(key: key, team: primary_team) do |view|
          view.name = name
          view.view_type = type
          view.filters = {}
        end
      end
    end

    def seed_code_model_profile!
      CodeModelProfile.ensure_default_for(workspace)
    end

    def seed_projects!
      PROJECTS.each do |attributes|
        workspace.projects.find_or_initialize_by(key: attributes.fetch(:key)).tap do |project|
          project.team = primary_team
          project.title = attributes.fetch(:title)
          project.description = project_description(attributes)
          project.repository_url = project_path_for(attributes).to_s
          project.status = attributes.fetch(:status)
          project.save!
        end
      end
    end

    def seed_repository_connections!
      PROJECTS.each do |attributes|
        path = project_path_for(attributes)
        workspace.repository_connections.find_or_initialize_by(url: path.to_s).tap do |connection|
          connection.provider = "local"
          connection.name = attributes.fetch(:title)
          connection.full_name = local_full_name_for(path)
          connection.default_branch = "main"
          connection.external_id = "ideal-matter-#{attributes.fetch(:key)}"
          connection.save!
        end
      end
    end

    def seed_execution_environments!
      PROJECTS.each do |attributes|
        project = workspace.projects.find_by!(key: attributes.fetch(:key))
        workspace.execution_environments.find_or_initialize_by(
          project: project,
          kind: "ephemeral_sandbox",
          name: "#{project.key} sandbox"
        ).tap do |environment|
          language = attributes.fetch(:language)
          environment.status = "ready"
          environment.metadata = environment.metadata.to_h.merge(
            ExecutionEnvironment.default_metadata_for(project)
          ).merge(
            "runner_mode" => "cloud_worker",
            "language" => language,
            "framework" => attributes.fetch(:framework),
            "docker_image" => docker_image_for(language),
            "source_path" => project.repository_url
          )
          environment.save!
        end
      end
    end

    def seed_billing!
      workspace.billing_subscriptions.find_or_initialize_by(stripe_subscription_id: "sub_marcin_lab_seed").tap do |subscription|
        subscription.plan = "team"
        subscription.status = "trialing"
        subscription.seats = workspace.memberships.count
        subscription.automation_minutes_used = 0
        subscription.current_period_end = 21.days.from_now
        subscription.save!
      end
    end

    def seed_cycle!
      workspace.cycles.find_or_initialize_by(team: primary_team, name: "Veas Portfolio Sprint").tap do |cycle|
        cycle.starts_on = Date.current.beginning_of_week
        cycle.ends_on = Date.current.beginning_of_week + 13.days
        cycle.status = "active"
        cycle.save!
      end
    end

    def seed_issues!
      issue_cycle = workspace.cycles.find_by!(team: primary_team, name: "Veas Portfolio Sprint")

      ISSUES.each do |attributes|
        status_name = attributes.fetch(:status)
        issue = workspace.issues.find_by(identifier: attributes.fetch(:identifier)) ||
          workspace.issues.find_by(identifier: legacy_identifier_for(attributes.fetch(:identifier))) ||
          workspace.issues.build(identifier: attributes.fetch(:identifier))

        issue.tap do |issue|
          issue.identifier = attributes.fetch(:identifier)
          issue.team = primary_team
          issue.project = workspace.projects.find_by!(key: attributes.fetch(:project_key))
          issue.cycle = status_name == "Backlog" ? nil : issue_cycle
          issue.issue_status = status(status_name)
          issue.assignee = user
          issue.title = attributes.fetch(:title)
          issue.description = issue_description(attributes)
          issue.priority = attributes.fetch(:priority)
          issue.estimate = estimate_for(attributes.fetch(:priority))
          issue.due_on = Date.current + 14.days if status_name.in?([ "Todo", "In Progress" ])
          issue.save!
          issue.labels = [ workspace.labels.find_by!(name: attributes.fetch(:label)) ]
        end
      end
    end

    def seed_objectives!
      workspace.objectives.find_or_create_by!(title: "Make the Veas portfolio agent-ready") do |objective|
        objective.body = <<~MARKDOWN
          Seed every active local Veas project into one xmode workspace so project work, automation runs, repository connections, and backlog decisions live in the same operational system.
        MARKDOWN
      end

      workspace.goals.find_or_initialize_by(title: "Connect local project inventory").tap do |goal|
        goal.metric = "seeded local projects"
        goal.target_value = PROJECTS.size.to_s
        goal.current_value = workspace.projects.where(key: PROJECTS.map { |project| project.fetch(:key) }).count.to_s
        goal.status = "open"
        goal.save!
      end

      workspace.plan_records.find_or_initialize_by(title: "Veas portfolio operating plan").tap do |plan|
        plan.status = "verified"
        plan.body = <<~MARKDOWN
          1. Keep Veas Career Platform as the anchor product.
          2. Treat protocol, CLI, and test generator projects as automation infrastructure.
          3. Keep experimental sports, trading, pose, mobile, and CAD projects in planned status until their fixtures and risk controls are clear.
          4. Use xmode issues and swarms to move each project through scoped, reviewable changes.
        MARKDOWN
        plan.save!
      end

      anchor_project.objectives.find_or_create_by!(workspace: workspace, title: "Make Veas easier to understand") do |objective|
        objective.body = <<~MARKDOWN
          Reduce duplicate product explanation, keep user-facing workflows grouped by intent, and make automation or MCP complexity available only when users need it.
        MARKDOWN
      end
    end

    def seed_schedule!
      pipeline = workspace.pipeline_definitions.find_by(key: "update-dependencies")
      return unless pipeline && anchor_project

      workspace.schedules.find_or_initialize_by(
        pipeline_definition: pipeline,
        schedulable: anchor_project,
        kind: "recurring"
      ).tap do |schedule|
        schedule.cron = "0 10 * * 1"
        schedule.status = "active"
        schedule.save!
      end
    end

    def seed_swarm_run!
      swarm = workspace.agent_swarm_definitions.find_by(key: "implementation-swarm")
      return unless swarm && anchor_project

      objective = "Inventory the local Veas project portfolio and prepare an agent-ready operating backlog."
      workspace.agent_swarm_runs.find_or_initialize_by(
        agent_swarm_definition: swarm,
        project: anchor_project,
        trigger: "seed",
        objective: objective
      ).tap do |run|
        run.user = user
        run.status = "completed"
        run.started_at ||= 2.hours.ago
        run.finished_at = run.started_at + 10.minutes
        run.member_results = [
          {
            "agent" => "planning-agent",
            "status" => "completed",
            "summary" => "Grouped Veas work around the Rails product, protocol, CLI, test tooling, and experimental project tracks."
          },
          {
            "agent" => "verification-agent",
            "status" => "completed",
            "summary" => "Confirmed local repository paths and seeded reviewable issues for the first operating cycle."
          }
        ]
        run.result_summary = "Seeded #{PROJECTS.size} local projects, #{ISSUES.size} issues, repository connections, execution environments, and an active maintenance schedule."
        run.save!
      end
    end

    def project_description(attributes)
      <<~MARKDOWN
        **Focus:** #{attributes.fetch(:focus)}

        **Stack:** #{attributes.fetch(:stack)}

        **Source:** `#{project_path_for(attributes)}`

        **Next step:** #{attributes.fetch(:next_step)}
      MARKDOWN
    end

    def issue_description(attributes)
      project = workspace.projects.find_by!(key: attributes.fetch(:project_key))
      <<~MARKDOWN
        ## Outcome

        #{attributes.fetch(:outcome)}

        ## Project context

        Project: #{project.title}
        Source: `#{project.repository_url}`
      MARKDOWN
    end

    def project_path_for(attributes)
      return anchor_repo if attributes[:path] == :anchor_repo

      project_root.join(attributes.fetch(:relative_path)).expand_path
    end

    def local_full_name_for(path)
      return "universe/veas" if path == anchor_repo

      relative = path.relative_path_from(project_root).to_s
      "veas/#{relative}"
    rescue ArgumentError
      path.basename.to_s
    end

    def docker_image_for(language)
      case language
      when "ruby" then ExecutionEnvironment::DEFAULT_RUBY_DOCKER_IMAGE
      when "python" then "python:3.12-bookworm"
      else ExecutionEnvironment::DEFAULT_NODE_DOCKER_IMAGE
      end
    end

    def estimate_for(priority)
      case priority
      when "urgent" then 8
      when "high" then 5
      when "medium" then 3
      else 2
      end
    end

    def status(name)
      primary_team.issue_statuses.find_by!(name: name)
    end

    def primary_team
      @primary_team ||= workspace.teams.find_by(key: TEAM_KEY) ||
        workspace.teams.where(key: LEGACY_TEAM_KEYS).first
    end

    def legacy_identifier_for(identifier)
      identifier.to_s.sub(/\AIM-/, "LAB-")
    end

    def anchor_project
      @anchor_project ||= workspace.projects.find_by(key: "veas-career-platform")
    end

    def owner_email
      ENV.fetch("MARCIN_WORKSPACE_EMAIL", DEFAULT_EMAIL)
    end

    def owner_name
      ENV.fetch("MARCIN_WORKSPACE_OWNER_NAME", "Marcin")
    end

    def owner_password
      ENV.fetch("MARCIN_WORKSPACE_PASSWORD", ENV.fetch("ADMIN_PASSWORD", DEFAULT_PASSWORD))
    end

    def workspace_name
      ENV.fetch("MARCIN_WORKSPACE_NAME", DEFAULT_WORKSPACE_NAME)
    end

    def workspace_slug
      ENV.fetch("MARCIN_WORKSPACE_SLUG", DEFAULT_WORKSPACE_SLUG)
    end
  end
end
