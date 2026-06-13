require "rails_helper"
require "open3"

RSpec.describe Sandboxes::Reaper do
  let(:workspace) { Workspace.create!(name: "Spec") }

  def make_session(run:, worktree:, status: "ready", expires_at: nil, step: nil, environment: nil, container_id: nil)
    workspace.sandbox_sessions.create!(
      pipeline_run: run,
      action_run_step: step,
      execution_environment: environment,
      kind: "docker_worktree",
      status: status,
      worktree_path: worktree&.to_s,
      expires_at: expires_at,
      container_id: container_id
    )
  end

  it "reaps expired sessions, reclaims the worktree, and preserves run artifacts" do
    run = workspace.pipeline_runs.create!(trigger: "manual")
    step = run.action_run_steps.create!(name: "Build", position: 0)
    worktree = Rails.root.join("storage", "runs", run.id.to_s, "worktree")
    artifact_dir = Rails.root.join("storage", "runs", run.id.to_s, step.id.to_s)
    worktree.mkpath
    worktree.join("app.rb").write("code")
    artifact_dir.mkpath
    artifact_dir.join("output.json").write("{}")
    session = make_session(run: run, step: step, worktree: worktree, status: "ready", expires_at: 1.hour.ago)

    result = described_class.call

    expect(result.expired_reaped).to eq(1)
    expect(session.reload.status).to eq("destroyed")
    expect(session.metadata).to include("reaped_reason" => "expired")
    expect(session.metadata).to have_key("worktree_reclaimed_at")
    expect(worktree).not_to exist
    expect(artifact_dir.join("output.json")).to exist
  ensure
    FileUtils.rm_rf(Rails.root.join("storage", "runs", run.id.to_s)) if defined?(run)
  end

  it "keeps a worktree still shared by another open session" do
    run = workspace.pipeline_runs.create!(trigger: "manual")
    step_a = run.action_run_steps.create!(name: "A", position: 0)
    step_b = run.action_run_steps.create!(name: "B", position: 1)
    worktree = Rails.root.join("storage", "runs", run.id.to_s, "worktree")
    worktree.mkpath
    expired = make_session(run: run, step: step_a, worktree: worktree, status: "ready", expires_at: 1.hour.ago)
    make_session(run: run, step: step_b, worktree: worktree, status: "running", expires_at: nil)

    described_class.call

    expect(expired.reload.status).to eq("destroyed")
    expect(worktree).to exist
  ensure
    FileUtils.rm_rf(Rails.root.join("storage", "runs", run.id.to_s)) if defined?(run)
  end

  it "sweeps destroyed sessions whose worktree is still on disk" do
    run = workspace.pipeline_runs.create!(trigger: "manual")
    worktree = Rails.root.join("storage", "runs", run.id.to_s, "worktree")
    worktree.mkpath
    session = make_session(run: run, worktree: worktree, status: "destroyed")

    result = described_class.call

    expect(result.worktrees_reclaimed).to eq(1)
    expect(worktree).not_to exist
    expect(session.reload.metadata).to have_key("worktree_reclaimed_at")
  ensure
    FileUtils.rm_rf(Rails.root.join("storage", "runs", run.id.to_s)) if defined?(run)
  end

  it "removes a recorded container through the docker engine on cleanup" do
    environment = workspace.execution_environments.create!(
      name: "sandbox", kind: "ephemeral_sandbox", status: "ready",
      metadata: { "runner_mode" => "docker", "docker_image" => "img" }
    )
    run = workspace.pipeline_runs.create!(trigger: "manual")
    session = make_session(run: run, worktree: nil, status: "destroyed", environment: environment, container_id: "container-xyz")
    allow(Open3).to receive(:capture3).and_return([ "", "", instance_double(Process::Status, success?: true, exitstatus: 0) ])

    described_class.cleanup(session)

    expect(Open3).to have_received(:capture3).with("docker", "rm", "-f", "container-xyz")
  end

  it "never raises out of cleanup" do
    run = workspace.pipeline_runs.create!(trigger: "manual")
    session = make_session(run: run, worktree: Rails.root.join("storage", "runs", run.id.to_s, "worktree"), status: "destroyed")
    allow(Sandboxes::Engine).to receive(:for).and_raise(StandardError, "boom")

    expect { described_class.cleanup(session) }.not_to raise_error
  ensure
    FileUtils.rm_rf(Rails.root.join("storage", "runs", run.id.to_s)) if defined?(run)
  end
end
