require "rails_helper"
require "open3"
require "fileutils"
require "securerandom"

RSpec.describe Sandboxes::ProjectMachine do
  let(:workspace) { Workspace.create!(name: "Spec") }
  let(:team) { workspace.teams.create!(name: "Engineering") }
  let(:project) { workspace.projects.create!(team: team, title: "Warm Project") }
  let(:source_repo) { Rails.root.join("tmp", "spec_project_source_#{SecureRandom.hex(4)}") }

  before do
    FileUtils.mkdir_p(source_repo)
    run_git("init", chdir: source_repo)
    File.write(source_repo.join("README.md"), "hello\n")
    run_git("add", ".", chdir: source_repo)
    run_git("-c", "user.email=t@example.com", "-c", "user.name=Test", "commit", "-m", "init", chdir: source_repo)
  end

  after do
    FileUtils.rm_rf(source_repo)
    FileUtils.rm_rf(Rails.root.join("storage", "project_machines", project.id.to_s))
  end

  def run_git(*args, chdir:)
    out, err, status = Open3.capture3("git", *args, chdir: chdir.to_s)
    raise "git #{args.join(' ')} failed: #{err}" unless status.success?

    out
  end

  it "clones a warm checkout and records a persistent machine environment" do
    machine = described_class.for(workspace: workspace, project: project)
    path = machine.ensure_checkout!(repo_url: source_repo.to_s)

    expect(path).to eq(Rails.root.join("storage", "project_machines", project.id.to_s, "repo"))
    expect(path.join("README.md")).to exist
    expect(machine.environment).to have_attributes(kind: "persistent_project_machine", status: "running")
    expect(machine.environment.metadata["checkout_path"]).to eq(path.to_s)
    expect(machine.environment.metadata["volume"]).to eq("xmode_proj_#{project.id}")
  end

  it "reuses the warm checkout on a second call instead of re-cloning" do
    machine = described_class.for(workspace: workspace, project: project)
    machine.ensure_checkout!(repo_url: source_repo.to_s)
    head_first = run_git("rev-parse", "HEAD", chdir: machine.checkout_path).strip
    machine.checkout_path.join(".xmode-marker").write("keep")

    machine.ensure_checkout!(repo_url: source_repo.to_s)

    expect(machine.checkout_path.join(".xmode-marker")).to exist
    expect(run_git("rev-parse", "HEAD", chdir: machine.checkout_path).strip).to eq(head_first)
  end

  it "adds a detached run worktree branched off the warm checkout" do
    run = workspace.pipeline_runs.create!(project: project, trigger: "manual")
    target = Rails.root.join("storage", "runs", run.id.to_s, "worktree")
    machine = described_class.for(workspace: workspace, project: project)
    machine.ensure_checkout!(repo_url: source_repo.to_s)

    machine.add_worktree!(target_path: target)

    expect(target.join("README.md")).to exist
    expect(target.join(".git")).to exist
    expect(run_git("rev-parse", "--abbrev-ref", "HEAD", chdir: target).strip).to eq("HEAD")
  ensure
    FileUtils.rm_rf(Rails.root.join("storage", "runs", run.id.to_s)) if defined?(run)
  end

  it "destroys the warm checkout and marks the machine destroyed" do
    machine = described_class.for(workspace: workspace, project: project)
    machine.ensure_checkout!(repo_url: source_repo.to_s)

    machine.destroy!

    expect(machine.checkout_path).not_to exist
    expect(machine.environment.reload.status).to eq("disabled")
  end

  it "is disabled unless XMODE_PROJECT_MACHINES is set" do
    expect(described_class.enabled?).to be_falsey
  end
end
