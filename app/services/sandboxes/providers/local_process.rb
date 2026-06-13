require "open3"

module Sandboxes
  module Providers
    # Host execution: runs the command in the worktree via Open3, optionally inside a
    # clean Bundler env (pipeline actions shell into project toolchains and must not
    # inherit xmode's bundler env; the ad-hoc terminal does not). This is the dev/test
    # path and the cloud_worker path whenever no sandbox engine is configured.
    class LocalProcess
      def initialize(execution_environment = nil)
        @execution_environment = execution_environment
      end

      def exec(command:, worktree_path:, stdin_data: command, unbundle: false, on_docker_missing: :raise, log_cloud_worker: false, run: nil, step: nil)
        if log_cloud_worker && @execution_environment&.cloud_worker? && run
          run.append_log("Cloud worker executing inside the hosted xmode worker container", step: step)
        end

        if unbundle
          Bundler.with_unbundled_env { capture(command, worktree_path) }
        else
          capture(command, worktree_path)
        end
      end

      def destroy(_session, keep_volume: false)
        # Host execution leaves no container or volume to tear down.
        nil
      end

      private

      def capture(command, worktree_path)
        Open3.capture3(command, chdir: worktree_path.to_s)
      end
    end
  end
end
