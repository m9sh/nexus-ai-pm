require "rails_helper"

RSpec.describe WorkspaceSeeds::MarcinWorkspaceSeeder do
  it "seeds an idempotent real personal workspace from the Veas project inventory" do
    project_root = Rails.root.join("tmp/spec-veas-projects")
    anchor_repo = Rails.root.join("tmp/spec-universe-veas")

    first = described_class.call(project_root: project_root, anchor_repo: anchor_repo)
    second = described_class.call(project_root: project_root, anchor_repo: anchor_repo)

    workspace = second.workspace
    user = second.user
    team = workspace.teams.find_by!(key: "ideal-matter")
    project_keys = described_class::PROJECTS.map { |project| project.fetch(:key) }
    issue_identifiers = described_class::ISSUES.map { |issue| issue.fetch(:identifier) }

    expect(first.workspace.id).to eq(workspace.id)
    expect(user.email).to eq("marcin@xmode.local")
    expect(user.name).to eq("Marcin")
    expect(user).not_to be_demo
    expect(workspace).not_to be_demo
    expect(workspace.name).to eq("Ideal Matter")
    expect(workspace.slug).to eq("ideal-matter")
    expect(workspace.billing_plan).to eq("team")
    expect(workspace.memberships.find_by!(user: user, team: team).role).to eq("owner")
    expect(team.issue_statuses.pluck(:name)).to include("Backlog", "Todo", "In Progress", "Done")
    expect(workspace.saved_views.where(team: team).pluck(:key)).to include("inbox", "automation-queue")
    expect(workspace.projects.where(key: project_keys).count).to eq(project_keys.size)
    expect(workspace.projects.pluck(:key)).to include("veas-career-platform", "hotcdn", "m9sh-platform", "veas-cli", "veas-protocol", "figma-cad")

    anchor_project = workspace.projects.find_by!(key: "veas-career-platform")
    cli_project = workspace.projects.find_by!(key: "veas-cli")

    expect(anchor_project.repository_url).to eq(anchor_repo.expand_path.to_s)
    expect(anchor_project.description).to include("Rails 8 career, documents, pursue, hiring, and remote MCP product")
    expect(cli_project.repository_url).to eq(project_root.join("veas-cli").expand_path.to_s)

    anchor_connection = workspace.repository_connections.find_by!(url: anchor_project.repository_url)
    cli_connection = workspace.repository_connections.find_by!(url: cli_project.repository_url)
    expect(anchor_connection).to have_attributes(provider: "local", full_name: "universe/veas")
    expect(cli_connection).to have_attributes(provider: "local", full_name: "veas/veas-cli")
    expect(workspace.repository_connections.where(external_id: "ideal-matter-veas-cli").count).to eq(1)

    anchor_environment = workspace.execution_environments.find_by!(project: anchor_project)
    pose_environment = workspace.execution_environments.find_by!(project: workspace.projects.find_by!(key: "pose-analysis"))
    expect(anchor_environment.metadata).to include(
      "runner_mode" => "cloud_worker",
      "language" => "ruby",
      "framework" => "rails",
      "source_path" => anchor_project.repository_url
    )
    expect(anchor_environment.docker_image).to eq(ExecutionEnvironment::DEFAULT_RUBY_DOCKER_IMAGE)
    expect(pose_environment.metadata).to include("language" => "python", "docker_image" => "python:3.12-bookworm")

    expect(workspace.issues.where(identifier: issue_identifiers).count).to eq(issue_identifiers.size)
    expect(workspace.issues.pluck(:identifier)).to include("IM-1", "IM-5", "IM-11")
    expect(workspace.issues.find_by!(identifier: "IM-1").labels.pluck(:name)).to eq([ "automation" ])
    expect(workspace.issues.find_by!(identifier: "IM-11")).to have_attributes(priority: "urgent", estimate: 8)

    expect(workspace.objectives.find_by(title: "Make the Veas portfolio agent-ready")).to be_present
    expect(anchor_project.objectives.find_by(title: "Make Veas easier to understand")).to be_present
    expect(workspace.goals.find_by!(title: "Connect local project inventory").current_value).to eq(project_keys.size.to_s)
    expect(workspace.plan_records.find_by!(title: "Veas portfolio operating plan").status).to eq("verified")
    expect(workspace.billing_subscriptions.find_by!(stripe_subscription_id: "sub_marcin_lab_seed").status).to eq("trialing")
    expect(workspace.schedules.where(kind: "recurring", status: "active").count).to eq(1)
    expect(workspace.agent_swarm_runs.where(trigger: "seed", status: "completed").count).to eq(1)
    expect(workspace.automation_runs.where(kind: "swarm", trigger: "seed").count).to eq(1)
    expect(workspace.code_model_profiles.find_by!(default_profile: true).provider).to eq("ollama")
  end
end
