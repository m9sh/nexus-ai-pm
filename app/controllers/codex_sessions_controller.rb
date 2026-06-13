class CodexSessionsController < AuthenticatedController
  before_action -> { require_permission!("manage_workspace") }
  before_action :require_codex_runtime_access!
  before_action :set_codex_session, only: %i[show message]

  def index
    @codex_sessions = current_workspace.codex_sessions.includes(:user, :project).recent.limit(25)
    load_session_options
    runtime = CodexSession.default_runtime_for(current_workspace)
    profile = default_code_model_profile
    @codex_session = current_workspace.codex_sessions.new(
      runtime: runtime,
      code_model_profile_id: profile&.id,
      model: CodexSession.default_model_for(current_workspace, runtime, profile: profile),
      cloud_environment_id: ENV["CODEX_CLOUD_ENV_ID"].presence,
      working_directory: CodexSession.default_working_directory,
      branch: ENV["CODEX_CLOUD_BRANCH"].presence,
      sandbox_mode: "workspace-write",
      approval_policy: "never"
    )
  end

  def show
    @codex_sessions = current_workspace.codex_sessions.includes(:user, :project).recent.limit(25)
    @messages = @codex_session.codex_session_messages.includes(:user).chronological
  end

  def create
    load_session_options
    codex_session = CodexSdk::Session.open!(
      workspace: current_workspace,
      user: current_user,
      objective: codex_session_params.fetch(:objective),
      title: codex_session_params[:title],
      runtime: codex_session_params[:runtime],
      code_model_profile_id: codex_session_params[:code_model_profile_id],
      model: codex_session_params[:model],
      cloud_environment_id: codex_session_params[:cloud_environment_id],
      branch: codex_session_params[:branch],
      working_directory: codex_session_params[:working_directory],
      sandbox_mode: codex_session_params[:sandbox_mode],
      approval_policy: codex_session_params[:approval_policy],
      source: "admin_codex_sessions"
    )
    current_workspace.audit_events.create!(
      user: current_user,
      auditable: codex_session,
      action: "codex_session.created",
      source: "app",
      metadata: {
        runtime: codex_session.runtime,
        model: codex_session.model,
        code_model_profile_id: codex_session.code_model_profile_id,
        cloud_environment_id: codex_session.cloud_environment_id
      }.compact
    )
    redirect_to codex_session_path(codex_session), notice: "AI session opened."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to codex_sessions_path, alert: e.record.errors.full_messages.to_sentence
  rescue CodexSdk::Runner::Error => e
    redirect_to codex_sessions_path, alert: e.message
  end

  def message
    content = params.require(:codex_session_message).fetch(:content).to_s.strip
    if content.blank?
      redirect_to codex_session_path(@codex_session), alert: "Message cannot be blank."
      return
    end

    CodexSdk::Session.interact!(@codex_session, content: content, user: current_user)
    redirect_to codex_session_path(@codex_session), notice: "Message sent to AI session."
  rescue CodexSdk::Runner::Error => e
    redirect_to codex_session_path(@codex_session), alert: e.message
  end

  private

  def require_codex_runtime_access!
    return if AiAccess.codex_sessions_allowed?(current_workspace)

    redirect_to settings_path(section: "models"), alert: AiAccess.model_access_message(current_workspace)
  end

  def set_codex_session
    @codex_session = current_workspace.codex_sessions.find(params[:id])
  end

  def load_session_options
    CodeModelProfile.ensure_default_for(current_workspace) if AiAccess.private_model_runtime_allowed?(current_workspace)
    @code_model_profiles = AiAccess.runnable_code_model_profiles(current_workspace)
    @runtime_options = CodexSession.runtime_options_for(current_workspace, include_mock: Rails.env.test?)
  end

  def default_code_model_profile
    @code_model_profiles&.first
  end

  def codex_session_params
    params.require(:codex_session).permit(
      :title,
      :objective,
      :runtime,
      :code_model_profile_id,
      :model,
      :cloud_environment_id,
      :branch,
      :working_directory,
      :sandbox_mode,
      :approval_policy
    )
  end
end
