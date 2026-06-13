class PipelineCodexMessagesController < AuthenticatedController
  before_action -> { require_permission!("run_code_actions") }
  before_action :set_run
  before_action :require_codex_runtime_access!

  def create
    content = params[:content].to_s.strip
    if content.blank?
      redirect_to pipeline_run_path(@run), alert: "Message cannot be blank."
      return
    end

    codex_session = @run.codex_sessions.recent.first || build_codex_session!
    CodexSdk::Session.interact!(codex_session, content: content, user: current_user)
    audit_message!(codex_session)

    redirect_to pipeline_run_path(@run), notice: "Message sent to AI session."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to pipeline_run_path(@run), alert: e.record.errors.full_messages.to_sentence
  rescue CodexSdk::Runner::Error => e
    redirect_to pipeline_run_path(@run), alert: e.message
  end

  private

  def require_codex_runtime_access!
    return if AiAccess.codex_sessions_allowed?(current_workspace)

    redirect_to pipeline_run_path(@run), alert: AiAccess.model_access_message(current_workspace)
  end

  def set_run
    @run = current_workspace.pipeline_runs.find(params[:pipeline_run_id])
  end

  def build_codex_session!
    CodeModelProfile.ensure_default_for(current_workspace) if AiAccess.private_model_runtime_allowed?(current_workspace)
    runtime = CodexSession.default_runtime_for(current_workspace)
    profile = runtime == CodexSession::MODEL_PROFILE_RUNTIME ? AiAccess.runnable_code_model_profiles(current_workspace).first : nil
    @run.codex_sessions.create!(
      workspace: current_workspace,
      user: current_user,
      project: @run.project,
      title: "Run ##{@run.id} AI chat",
      objective: session_objective,
      runtime: runtime,
      code_model_profile_id: profile&.id,
      model: CodexSession.default_model_for(current_workspace, runtime, profile: profile),
      cloud_environment_id: ENV["CODEX_CLOUD_ENV_ID"].presence,
      branch: ENV["CODEX_CLOUD_BRANCH"].presence,
      working_directory: CodexSession.default_working_directory,
      sandbox_mode: "workspace-write",
      approval_policy: "never",
      metadata: {
        "source" => "pipeline_run_chat",
        "pipeline_run_id" => @run.id,
        "interactive_chat" => true,
        "model_profile" => runtime == CodexSession::MODEL_PROFILE_RUNTIME,
        "code_model_profile_id" => profile&.id,
        "code_model_provider" => profile&.provider,
        "codex_cli" => runtime.in?(CodexSession::CODEX_RUNTIMES),
        "docker_cli" => runtime == "docker_cli",
        "cloud_cli" => runtime == "cloud_subscription"
      }.compact
    )
  end

  def session_objective
    [
      "You are the workspace AI assistant attached to pipeline run ##{@run.id}.",
      "Work as the development agent for this run: answer conversationally, inspect the real project context when needed, and make code changes through the configured AI runtime when asked.",
      "Pipeline: #{@run.pipeline_definition&.name || "Pipeline run"}",
      "Status: #{@run.display_status}",
      ("Project: #{@run.project.title}" if @run.project),
      ("Issue: #{@run.issue.identifier} - #{@run.issue.title}" if @run.issue),
      "Run objective: #{run_objective}"
    ].compact.join("\n")
  end

  def run_objective
    context = (@run.input_context || {}).to_h
    context["objective"].presence ||
      @run.action_run_steps.order(:position).map { |step| (step.input_json || {}).to_h["objective"].presence }.compact.first ||
      @run.issue&.title ||
      "Objective not captured."
  end

  def audit_message!(codex_session)
    Audit::Recorder.call(
      workspace: current_workspace,
      user: current_user,
      auditable: codex_session,
      action: "codex_session.message_created",
      source: "app",
      metadata: {
        pipeline_run_id: @run.id,
        codex_session_id: codex_session.id,
        runtime: codex_session.runtime,
        model: codex_session.model
      },
      request: request
    )
  end
end
