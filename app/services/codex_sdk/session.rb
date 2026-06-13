module CodexSdk
  class Session
    def self.open!(workspace:, objective:, user: nil, project: nil, pipeline_run: nil, sandbox_session: nil, **options)
      new(
        workspace: workspace,
        user: user,
        project: project,
        pipeline_run: pipeline_run,
        sandbox_session: sandbox_session,
        options: options
      ).open!(objective: objective)
    end

    def self.interact!(codex_session, content:, user: nil)
      new(
        workspace: codex_session.workspace,
        user: user,
        options: {}
      ).interact!(codex_session, content: content)
    end

    def initialize(workspace:, user:, options:, project: nil, pipeline_run: nil, sandbox_session: nil)
      @workspace = workspace
      @user = user
      @project = project
      @pipeline_run = pipeline_run
      @sandbox_session = sandbox_session
      @options = options
    end

    def open!(objective:)
      runtime = @options[:runtime].presence || default_runtime
      profile = code_model_profile_for(runtime)
      raise CodexSdk::Runner::Error, AiAccess.model_access_message(@workspace) unless AiAccess.session_runtime_allowed?(@workspace, runtime, profile: profile)

      codex_session = @workspace.codex_sessions.create!(
        user: @user,
        project: @project,
        pipeline_run: @pipeline_run,
        sandbox_session: @sandbox_session,
        title: @options[:title].presence || objective.to_s.first(80),
        objective: objective,
        runtime: runtime,
        code_model_profile_id: profile&.id,
        model: @options[:model].presence || default_model(runtime, profile),
        cloud_environment_id: @options[:cloud_environment_id].presence,
        branch: @options[:branch].presence,
        working_directory: @options[:working_directory].presence,
        sandbox_mode: @options[:sandbox_mode].presence || "workspace-write",
        approval_policy: @options[:approval_policy].presence || "never",
        metadata: session_metadata
      )

      interact!(codex_session, content: objective)
      codex_session
    end

    def interact!(codex_session, content:)
      unless AiAccess.session_runtime_allowed?(codex_session.workspace, codex_session.runtime, profile: codex_session.code_model_profile)
        raise CodexSdk::Runner::Error, AiAccess.model_access_message(codex_session.workspace)
      end

      message = codex_session.codex_session_messages.create!(
        user: @user,
        role: "user",
        status: "queued",
        content: content
      )
      CodexSessionMessageJob.perform_later(message.id)
      message
    end

    private

    def default_runtime
      CodexSession.default_runtime_for(@workspace)
    end

    def default_model(runtime = @options[:runtime].presence || default_runtime, profile = nil)
      CodexSession.default_model_for(@workspace, runtime, profile: profile)
    end

    def session_metadata
      runtime = @options[:runtime].presence || default_runtime
      profile = code_model_profile_for(runtime)
      {
        "source" => @options[:source].presence || "xmode_sdk",
        "subscription_mode" => @options.fetch(:subscription_mode, true),
        "codex_cli" => runtime.in?(CodexSession::CODEX_RUNTIMES),
        "cloud_cli" => runtime == "cloud_subscription",
        "model_profile" => runtime == CodexSession::MODEL_PROFILE_RUNTIME,
        "code_model_profile_id" => profile&.id,
        "code_model_profile_name" => profile&.name,
        "code_model_provider" => profile&.provider
      }.compact
    end

    def code_model_profile_for(runtime)
      return unless runtime.to_s == CodexSession::MODEL_PROFILE_RUNTIME

      profile_id = @options[:code_model_profile_id].presence
      if profile_id.present?
        @workspace.code_model_profiles.active.find_by(id: profile_id)
      else
        AiAccess.runnable_code_model_profiles(@workspace).first || CodeModelProfile.ensure_default_for(@workspace)
      end
    end
  end
end
