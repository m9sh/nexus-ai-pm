require "rails_helper"

RSpec.describe CodexSdk::Runner do
  before { allow(AiAccess).to receive(:session_runtime_allowed?).and_return(true) }

  it "binds the agent working directory to the bound sandbox worktree" do
    workspace = Workspace.create!(name: "Spec")
    run = workspace.pipeline_runs.create!(trigger: "manual")
    worktree = Rails.root.join("storage", "runs", run.id.to_s, "worktree").to_s
    sandbox = run.sandbox_sessions.create!(workspace: workspace, kind: "docker_worktree", status: "ready", worktree_path: worktree)
    session = workspace.codex_sessions.create!(
      title: "Dev", objective: "edit the repo", runtime: "local_cli", model: "gpt-5.5",
      sandbox_session: sandbox, status: "queued"
    )
    message = session.codex_session_messages.create!(role: "user", status: "queued", content: "go")
    runner = described_class.new(message)

    expect(runner.send(:session_working_directory)).to eq(worktree)
    expect(runner.send(:codex_exec_command)).to include("-C", worktree)
  end

  it "falls back to the session working directory when no sandbox is bound" do
    workspace = Workspace.create!(name: "Spec")
    scratch = Rails.root.join("storage", "codex_sessions").to_s
    session = workspace.codex_sessions.create!(
      title: "Dev", objective: "edit the repo", runtime: "local_cli", model: "gpt-5.5",
      working_directory: scratch, status: "queued"
    )
    message = session.codex_session_messages.create!(role: "user", status: "queued", content: "go")
    runner = described_class.new(message)

    expect(runner.send(:session_working_directory)).to eq(scratch)
  end
end
