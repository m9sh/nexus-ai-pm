class AiAccess
  INTERNAL_WORKSPACE_SLUG = "ideal-matter".freeze

  def self.internal_model_workspace?(workspace)
    workspace.present? && !workspace.demo? && workspace.slug == INTERNAL_WORKSPACE_SLUG
  end

  def self.demo_workspace?(workspace)
    workspace&.demo?
  end

  def self.private_model_runtime_allowed?(workspace)
    internal_model_workspace?(workspace)
  end

  def self.claude_runtime_configured?
    ENV["ANTHROPIC_API_KEY"].present? || ENV["CLAUDE_CODE_OAUTH_TOKEN"].present?
  end

  def self.claude_cli_runtime_allowed?(workspace)
    return false unless model_profiles_allowed?(workspace)

    private_model_runtime_allowed?(workspace) || claude_runtime_configured?
  end

  def self.codex_sessions_allowed?(workspace)
    ai_sessions_allowed?(workspace)
  end

  def self.ai_sessions_allowed?(workspace)
    return false unless model_profiles_allowed?(workspace)

    private_model_runtime_allowed?(workspace) || runnable_code_model_profiles(workspace).any? || claude_runtime_configured?
  end

  def self.session_runtime_allowed?(workspace, runtime, profile: nil)
    return false unless model_profiles_allowed?(workspace)

    case runtime.to_s
    when "model_profile"
      profile.present? ? profile.workspace_id == workspace.id && profile.runnable? : runnable_code_model_profiles(workspace).any?
    when "mock"
      Rails.env.test?
    when "claude_cli", "claude_docker_cli"
      claude_cli_runtime_allowed?(workspace)
    else
      private_model_runtime_allowed?(workspace)
    end
  end

  def self.model_profiles_allowed?(workspace)
    workspace.present? && !demo_workspace?(workspace)
  end

  def self.byok_required?(workspace)
    model_profiles_allowed?(workspace) && !private_model_runtime_allowed?(workspace)
  end

  def self.provider_options_for(workspace)
    return [] unless model_profiles_allowed?(workspace)
    return CodeModelProfile::PROVIDERS if private_model_runtime_allowed?(workspace)

    %w[openai anthropic]
  end

  def self.runnable_code_model_profiles(workspace)
    return [] unless model_profiles_allowed?(workspace)

    workspace.code_model_profiles.active.order(default_profile: :desc, created_at: :asc, id: :asc).select(&:runnable?)
  end

  def self.model_access_label(workspace)
    return "Disabled for demo" if demo_workspace?(workspace)
    return "Internal Codex & Claude runtimes" if private_model_runtime_allowed?(workspace)
    return "Claude Code runtime" if claude_runtime_configured?

    "BYOK required"
  end

  def self.model_access_message(workspace)
    return "Demo workspaces show deterministic product walkthroughs and cannot run AI models." if demo_workspace?(workspace)
    return "Ideal Matter can use the internal Codex, Claude Code, and Ollama runtimes." if private_model_runtime_allowed?(workspace)

    "Add an OpenAI or Anthropic BYOK profile, or set ANTHROPIC_API_KEY for the Claude Code runtime, before running model-backed actions."
  end
end
