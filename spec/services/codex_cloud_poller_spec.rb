require "rails_helper"

RSpec.describe CodexCloud::Poller do
  let(:workspace) { Workspace.create!(name: "Spec") }

  before do
    allow(AiAccess).to receive(:session_runtime_allowed?).and_return(true)
    allow_any_instance_of(CodexSession).to receive(:broadcast_thread!)
  end

  def cloud_session(task_id: "task-1", status: "running")
    session = workspace.codex_sessions.create!(
      title: "Cloud", objective: "ship the feature", runtime: "cloud_subscription",
      model: "codex-cloud", cloud_environment_id: "env-1", status: status, cloud_task_id: task_id
    )
    session.codex_session_messages.create!(role: "user", status: "running", content: "go")
    session
  end

  def client_returning(state:, transcript: nil, diff: nil, raw: {})
    result = CodexCloud::Client::Result.new(state: state, transcript: transcript, diff: diff, raw: raw)
    instance_double(CodexCloud::Client).tap { |client| allow(client).to receive(:status).and_return(result) }
  end

  it "fails fast when there is no cloud task id" do
    session = cloud_session(task_id: nil)
    result = described_class.call(session, client: client_returning(state: "running"))

    expect(result.success?).to be(false)
    expect(result.error).to eq(:no_task)
  end

  it "keeps polling while running and streams transcript progress" do
    session = cloud_session
    result = described_class.call(session, client: client_returning(state: "running", transcript: "working..."))

    expect(result.state).to eq(:running)
    expect(session.reload.status).to eq("running")
    expect(session.metadata["cloud_state"]).to eq("running")
    expect(session.latest_message.response).to eq("working...")
  end

  it "completes the session and captures the diff on success" do
    session = cloud_session
    result = described_class.call(session, client: client_returning(state: "completed", transcript: "done", diff: "diff --git a b"))

    expect(result.state).to eq(:completed)
    expect(session.reload.status).to eq("ready")
    expect(session.metadata).to include("cloud_state" => "completed", "cloud_diff_present" => true)
    message = session.latest_message
    expect(message.status).to eq("completed")
    expect(message.response).to eq("done")
    expect(message.metadata["cloud_diff"]).to eq("diff --git a b")
  end

  it "fails the session and records the error" do
    session = cloud_session
    result = described_class.call(session, client: client_returning(state: "failed", raw: { "error" => "boom" }))

    expect(result.state).to eq(:failed)
    expect(session.reload.status).to eq("failed")
    expect(session.last_error).to eq("boom")
    expect(session.latest_message.status).to eq("failed")
  end

  it "sweeps pending cloud sessions into poll jobs" do
    session = cloud_session
    cloud_session(task_id: "task-2", status: "ready") # not pending -> excluded

    expect(CodexCloudPollJob).to receive(:perform_later).with(session.id)
    described_class.sweep
  end
end
