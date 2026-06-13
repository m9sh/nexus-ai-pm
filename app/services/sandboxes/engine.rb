require "open3"
require "pathname"

module Sandboxes
  # The single seam for running a command inside a sandbox worktree. Pipeline
  # actions (Runners::LocalShell), the ad-hoc terminal (Sandboxes::CommandRunner),
  # and (later) the agent CLI runtimes all execute through one adapter, so docker
  # resource limits, the production volume-mount fix, and the storage-root guard
  # live in one place instead of three.
  #
  # Adapters return a raw [stdout, stderr, status] triple (status responds to
  # #success? / #exitstatus) so callers keep their own artifact/log/evidence logic.
  class Engine
    DOCKER_RUNNER_MODE = "docker".freeze
    CLOUD_WORKER_RUNNER_MODE = "cloud_worker".freeze

    FailedStatus = Struct.new(:exitstatus) do
      def success?
        false
      end
    end

    def self.storage_root
      Rails.root.join("storage", "runs").cleanpath
    end

    def self.inside_storage_root?(path)
      Pathname.new(path.to_s).cleanpath.to_s.start_with?("#{storage_root}/")
    end

    # Picks the adapter for an execution environment's runner_mode. "docker" always
    # containerizes; "cloud_worker" containerizes only when a sandbox engine is
    # configured (production), otherwise it runs on the host exactly as before
    # (dev/test) so existing behavior and specs are unchanged by default.
    def self.for(execution_environment)
      if docker_target?(execution_environment)
        Providers::DockerEngine.new(execution_environment)
      else
        Providers::LocalProcess.new(execution_environment)
      end
    end

    def self.docker_target?(execution_environment)
      return false if execution_environment.nil?

      case execution_environment.runner_mode
      when DOCKER_RUNNER_MODE
        true
      when CLOUD_WORKER_RUNNER_MODE
        engine_configured?
      else
        false
      end
    end

    # Gating flag: cloud_worker becomes a real container only when an engine host or
    # an explicit docker engine is configured (set in production via deploy.yml).
    def self.engine_configured?
      ENV["XMODE_SANDBOX_DOCKER_HOST"].present? ||
        ENV.fetch("XMODE_SANDBOX_ENGINE", "").to_s.strip.downcase == "docker"
    end
  end
end
