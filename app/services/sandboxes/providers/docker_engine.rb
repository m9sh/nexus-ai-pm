require "open3"

module Sandboxes
  module Providers
    # Containerized execution. Two mount strategies:
    #   * bind (dev): `-v <worktree>:/workspace -w /workspace` — byte-identical to the
    #     historical argv, so it keeps working against a host-local docker daemon.
    #   * volume (prod): `--volume <vol>:/rails/storage -w <worktree>` plus resource
    #     limits. Required because a sibling container spawned from the containerized
    #     job runner cannot bind-mount a path that exists only inside the job
    #     container's volume — the host daemon would resolve `/rails/storage/...` on
    #     the host, where it is empty. The named volume is the only thing both see.
    #     Selected by XMODE_SANDBOX_STORAGE_VOLUME / CODEX_DOCKER_STORAGE_VOLUME.
    #
    # Mirrors the proven flag set from CodexSdk::Runner#docker_cli_command. Resource
    # limits are applied only in volume (prod) mode so the dev/bind argv is unchanged.
    class DockerEngine
      def initialize(execution_environment)
        @execution_environment = execution_environment
      end

      def exec(command:, worktree_path:, stdin_data: command, unbundle: false, on_docker_missing: :raise, log_cloud_worker: false, run: nil, step: nil)
        run&.append_log("Docker image: #{image}", step: step)
        Open3.capture3(*docker_argv(worktree_path), stdin_data: stdin_data)
      rescue Errno::ENOENT
        message = "Docker runner selected but docker is not available on this host"
        raise message if on_docker_missing == :raise

        [ "", message, Sandboxes::Engine::FailedStatus.new(nil) ]
      end

      # Tears down a persistent container/volume recorded on the session. No-op for
      # ephemeral `docker run --rm` execution (container_id is blank); becomes load
      # bearing once persistent project machines (Phase C) populate these fields.
      def destroy(session, keep_volume: false)
        remove_container(session.container_id)
        remove_volume(session) unless keep_volume
        nil
      end

      private

      def remove_container(container_id)
        return if container_id.blank?

        Open3.capture3("docker", "rm", "-f", container_id)
      rescue Errno::ENOENT
        nil
      end

      def remove_volume(session)
        volume = session.metadata.to_h["sandbox_volume"].presence
        return if volume.blank?

        Open3.capture3("docker", "volume", "rm", volume)
      rescue Errno::ENOENT
        nil
      end

      def docker_argv(worktree_path)
        if storage_volume.present?
          [
            "docker", "run", "--rm",
            *resource_limit_args,
            *security_args,
            "--volume", "#{storage_volume}:/rails/storage",
            "-w", worktree_path.to_s,
            image, "sh", "-s"
          ]
        else
          [
            "docker", "run", "--rm",
            "-v", "#{worktree_path}:/workspace",
            "-w", "/workspace",
            image, "sh", "-s"
          ]
        end
      end

      def resource_limit_args
        [
          "--cpus", limit("CPUS", "CPUS", "2"),
          "--memory", limit("MEMORY", "MEMORY", "4g"),
          "--pids-limit", limit("PIDS", "PIDS_LIMIT", "512"),
          "--tmpfs", "/tmp:rw,exec,nosuid,size=#{limit("TMPFS", "TMPFS_SIZE", "1g")}",
          "--network", limit("NETWORK", "NETWORK", "bridge")
        ]
      end

      def limit(sandbox_suffix, codex_suffix, default)
        ENV["XMODE_SANDBOX_#{sandbox_suffix}"].presence ||
          ENV["CODEX_DOCKER_#{codex_suffix}"].presence ||
          default
      end

      # Hardening applied to prod sandbox containers: drop all Linux capabilities and
      # forbid privilege escalation. The workspace volume and /tmp tmpfs stay
      # writable. A read-only root filesystem is opt-in (XMODE_SANDBOX_READONLY_ROOT)
      # because it breaks workloads that write outside the workspace (e.g. ~/.cache).
      # The docker socket is never mounted into a sandbox container.
      def security_args
        args = [ "--cap-drop", "ALL", "--security-opt", "no-new-privileges" ]
        args << "--read-only" if readonly_root?
        args
      end

      def readonly_root?
        ActiveModel::Type::Boolean.new.cast(ENV["XMODE_SANDBOX_READONLY_ROOT"])
      end

      def storage_volume
        ENV["XMODE_SANDBOX_STORAGE_VOLUME"].presence || ENV["CODEX_DOCKER_STORAGE_VOLUME"].presence
      end

      def image
        @execution_environment.docker_image
      end
    end
  end
end
