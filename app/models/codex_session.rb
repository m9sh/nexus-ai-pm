class CodexSession < ApplicationRecord
  STATUSES = %w[queued running ready failed closed].freeze
  MODEL_PROFILE_RUNTIME = "model_profile".freeze
  CODEX_RUNTIMES = %w[cloud_subscription docker_cli local_cli].freeze
  CLAUDE_RUNTIMES = %w[claude_cli claude_docker_cli].freeze
  RUNTIMES = ([ MODEL_PROFILE_RUNTIME ] + CODEX_RUNTIMES + CLAUDE_RUNTIMES + %w[mock]).freeze
  SANDBOX_MODES = %w[read-only workspace-write danger-full-access].freeze
  APPROVAL_POLICIES = %w[never on-failure on-request untrusted].freeze
  DEFAULT_CLI_MODEL = "gpt-5.5"
  DEFAULT_CLAUDE_CLI_MODEL = "claude-opus-4-8"

  attr_writer :code_model_profile_id

  belongs_to :workspace
  belongs_to :user, optional: true
  belongs_to :project, optional: true
  belongs_to :pipeline_run, optional: true
  belongs_to :sandbox_session, optional: true
  has_many :codex_session_messages, dependent: :destroy

  before_validation :assign_defaults

  validates :status, inclusion: { in: STATUSES }
  validates :runtime, inclusion: { in: RUNTIMES }
  validates :sandbox_mode, inclusion: { in: SANDBOX_MODES }
  validates :approval_policy, inclusion: { in: APPROVAL_POLICIES }
  validates :model, :title, :objective, presence: true
  validates :cloud_environment_id, presence: true, if: :cloud_subscription?
  validate :runtime_allowed_for_workspace
  validate :model_profile_available, if: :model_profile?

  scope :recent, -> { order(updated_at: :desc, created_at: :desc) }

  def self.default_runtime_for(workspace)
    return MODEL_PROFILE_RUNTIME if AiAccess.runnable_code_model_profiles(workspace).any?
    return default_runtime if AiAccess.private_model_runtime_allowed?(workspace)
    return claude_default_runtime if AiAccess.claude_cli_runtime_allowed?(workspace)

    MODEL_PROFILE_RUNTIME
  end

  def self.default_model_for(workspace, runtime = default_runtime_for(workspace), profile: nil)
    return default_model(runtime) unless runtime.to_s == MODEL_PROFILE_RUNTIME

    profile ||= AiAccess.runnable_code_model_profiles(workspace).first
    profile&.model || CodeModelProfile::DEFAULT_MODELS.fetch("openai")
  end

  def self.runtime_options_for(workspace, include_mock: Rails.env.test?)
    options = []
    options << [ runtime_label(MODEL_PROFILE_RUNTIME), MODEL_PROFILE_RUNTIME ] if AiAccess.runnable_code_model_profiles(workspace).any?
    options += CODEX_RUNTIMES.map { |runtime| [ runtime_label(runtime), runtime ] } if AiAccess.private_model_runtime_allowed?(workspace)
    options += CLAUDE_RUNTIMES.map { |runtime| [ runtime_label(runtime), runtime ] } if AiAccess.claude_cli_runtime_allowed?(workspace)
    options << [ runtime_label("mock"), "mock" ] if include_mock
    options
  end

  def self.default_runtime
    ENV.fetch("CODEX_SDK_RUNTIME", "local_cli")
  end

  def self.claude_default_runtime
    runtime = ENV.fetch("CLAUDE_SDK_RUNTIME", "claude_docker_cli")
    runtime.in?(CLAUDE_RUNTIMES) ? runtime : "claude_docker_cli"
  end

  def self.default_model(runtime = default_runtime)
    case runtime.to_s
    when "cloud_subscription" then ENV.fetch("CODEX_CLOUD_MODEL", "codex-cloud")
    when "claude_cli", "claude_docker_cli" then ENV.fetch("CLAUDE_CLI_MODEL", DEFAULT_CLAUDE_CLI_MODEL)
    when "mock" then "codex-mock"
    else ENV.fetch("CODEX_CLI_MODEL", ENV.fetch("CODEX_MODEL", DEFAULT_CLI_MODEL))
    end
  end

  def self.default_working_directory
    ENV["CODEX_WORKING_DIRECTORY"].presence || Rails.root.join("storage", "codex_sessions").to_s
  end

  def cloud_subscription?
    runtime == "cloud_subscription"
  end

  def local_cli?
    runtime == "local_cli"
  end

  def docker_cli?
    runtime == "docker_cli"
  end

  def claude_cli?
    runtime == "claude_cli"
  end

  def claude_docker_cli?
    runtime == "claude_docker_cli"
  end

  def claude_runtime?
    runtime.in?(CLAUDE_RUNTIMES)
  end

  def codex_cli_runtime?
    runtime.in?(%w[local_cli docker_cli])
  end

  def cli_runtime?
    codex_cli_runtime? || claude_runtime?
  end

  def mock?
    runtime == "mock"
  end

  def model_profile?
    runtime == MODEL_PROFILE_RUNTIME
  end

  def code_model_profile_id
    @code_model_profile_id.presence || metadata.to_h["code_model_profile_id"].presence
  end

  def code_model_profile
    return if code_model_profile_id.blank?

    workspace.code_model_profiles.find_by(id: code_model_profile_id)
  end

  def pending?
    status.in?(%w[queued running])
  end

  def ready?
    status == "ready"
  end

  def failed?
    status == "failed"
  end

  def closed?
    status == "closed"
  end

  def display_status
    status.tr("_", " ").titleize
  end

  def runtime_label
    self.class.runtime_label(runtime)
  end

  def self.runtime_label(runtime)
    case runtime.to_s
    when MODEL_PROFILE_RUNTIME then "Model profile"
    when "cloud_subscription" then "Codex Cloud"
    when "docker_cli" then "Docker CLI"
    when "local_cli" then "Local CLI"
    when "claude_cli" then "Claude Code (host)"
    when "claude_docker_cli" then "Claude Code (Docker)"
    else runtime.to_s.titleize
    end
  end

  def connection_label
    return [ code_model_profile&.name, code_model_profile&.display_provider ].compact.join(" - ") if model_profile?
    return "Cloud environment #{cloud_environment_id}" if cloud_subscription?
    return working_directory if working_directory.present?

    runtime_label
  end

  def latest_message
    codex_session_messages.order(created_at: :desc).first
  end

  def stream_key
    [ workspace, user || :workspace, :codex_sessions ]
  end

  def broadcast_thread!
    Turbo::StreamsChannel.broadcast_replace_to(
      stream_key,
      target: ActionView::RecordIdentifier.dom_id(self, :thread),
      partial: "codex_sessions/thread",
      locals: { codex_session: self }
    )
    return if pipeline_run_id.blank?

    Turbo::StreamsChannel.broadcast_replace_to(
      stream_key,
      target: ActionView::RecordIdentifier.dom_id(self, :pipeline_thread),
      partial: "pipeline_runs/codex_session_thread_item",
      locals: { codex_session: self }
    )
  end

  private

  def assign_defaults
    self.status = status.presence || "queued"
    self.runtime = runtime.presence || self.class.default_runtime_for(workspace)
    assign_model_profile_defaults if model_profile?
    self.model = model.presence || self.class.default_model_for(workspace, runtime, profile: code_model_profile)
    self.title = objective.to_s.first(80) if title.blank? && objective.present?
    self.cloud_environment_id = cloud_environment_id.presence || ENV["CODEX_CLOUD_ENV_ID"].presence
    self.working_directory = working_directory.presence || self.class.default_working_directory if cli_runtime?
    self.branch = branch.presence || ENV["CODEX_CLOUD_BRANCH"].presence
    self.sandbox_mode = sandbox_mode.presence || "workspace-write"
    self.approval_policy = approval_policy.presence || "never"
    self.metadata ||= {}
  end

  def assign_model_profile_defaults
    profile = code_model_profile
    profile ||= AiAccess.runnable_code_model_profiles(workspace).first if code_model_profile_id.blank?
    return unless profile

    @code_model_profile_id = profile.id
    self.metadata = metadata.to_h.merge(
      "code_model_profile_id" => profile.id,
      "code_model_profile_name" => profile.name,
      "code_model_provider" => profile.provider
    )
    self.model = profile.model
  end

  def runtime_allowed_for_workspace
    return if workspace.blank?
    return if AiAccess.session_runtime_allowed?(workspace, runtime, profile: code_model_profile)

    errors.add(:runtime, AiAccess.model_access_message(workspace))
  end

  def model_profile_available
    profile = code_model_profile
    if profile.blank?
      errors.add(:base, "Select a runnable model profile")
    elsif !profile.runnable?
      errors.add(:base, "#{profile.name} is not runnable")
    end
  end
end
