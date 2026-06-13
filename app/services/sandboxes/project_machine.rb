require "open3"

module Sandboxes
  # A warm, per-project checkout that persists across runs in the shared storage
  # volume (storage/project_machines/<project_id>/repo). Run sandboxes branch a fresh
  # `git worktree` off it instead of doing a `git clone --depth 1` every time, which
  # makes iterative development fast and avoids re-downloading the repo per run.
  #
  # Because the checkout lives under storage/ (the xmode_storage volume in prod), the
  # same path works on the host (dev) and inside the volume (prod) — no dedicated
  # long-lived container is required for the checkout itself. Caching language deps
  # (bundle/node_modules) inside the machine is a later extension.
  #
  # Gated behind XMODE_PROJECT_MACHINES; when disabled, Runners::LocalShell keeps
  # cloning per run (the dev/test default, so existing specs are unchanged).
  class ProjectMachine < ApplicationService
    ENABLED_FLAG = "XMODE_PROJECT_MACHINES".freeze
    MACHINE_KIND = "persistent_project_machine".freeze

    def self.enabled?
      ActiveModel::Type::Boolean.new.cast(ENV[ENABLED_FLAG])
    end

    def self.for(workspace:, project:)
      new(workspace: workspace, project: project)
    end

    def initialize(workspace:, project:)
      @workspace = workspace
      @project = project
    end

    # Ensure a warm full checkout exists and is current; returns its path.
    def ensure_checkout!(repo_url:)
      raise ArgumentError, "ProjectMachine requires a project" if @project.nil?

      mark_running!
      if checkout_ready?(repo_url)
        refresh_checkout!
      else
        clone_checkout!(repo_url)
      end
      checkout_path
    end

    # Branch a detached run worktree off the warm checkout into target_path.
    def add_worktree!(target_path:, base_ref: nil)
      prune_worktrees!
      reset_worktree_path!(target_path)
      ok = system(
        "git", "-C", checkout_path.to_s, "worktree", "add", "--detach",
        target_path.to_s, base_ref || default_ref,
        out: File::NULL, err: File::NULL
      )
      raise "Failed to add run worktree from project machine" unless ok

      target_path
    end

    def sleep!
      # Container/volume teardown for cached deps is a later extension; for now this
      # just records that the machine is idle while retaining the warm checkout.
      environment.update!(status: "sleeping", last_used_at: Time.current)
    end

    def destroy!
      FileUtils.rm_rf(machine_root) if inside_machine_storage?(machine_root)
      environment.update!(status: "disabled")
    end

    def checkout_path
      machine_root.join("repo")
    end

    def environment
      @environment ||= @workspace.execution_environments.find_or_initialize_by(
        project: @project, kind: MACHINE_KIND, name: machine_name
      ).tap do |env|
        env.status ||= "provisioning"
        env.metadata = ExecutionEnvironment.default_metadata_for(@project)
          .merge("machine" => MACHINE_KIND, "checkout_path" => checkout_path.to_s, "volume" => volume_name)
          .merge(env.metadata.to_h)
        env.save! if env.new_record? || env.changed?
      end
    end

    private

    def mark_running!
      environment.update!(status: "running", last_used_at: Time.current)
    end

    def checkout_ready?(repo_url)
      checkout_path.join(".git").exist? && origin_url == repo_url.to_s
    end

    def clone_checkout!(repo_url)
      FileUtils.rm_rf(machine_root) if inside_machine_storage?(machine_root)
      FileUtils.mkdir_p(machine_root)
      ok = system("git", "clone", repo_url, checkout_path.to_s, out: File::NULL, err: File::NULL)
      raise "Project machine clone failed for #{repo_url}" unless ok
    end

    def refresh_checkout!
      system("git", "-C", checkout_path.to_s, "fetch", "--prune", "origin", out: File::NULL, err: File::NULL)
      prune_worktrees!
    end

    def prune_worktrees!
      system("git", "-C", checkout_path.to_s, "worktree", "prune", out: File::NULL, err: File::NULL)
    end

    def reset_worktree_path!(path)
      clean = Pathname.new(path.to_s).cleanpath
      raise "Refusing to reset worktree outside run storage" unless Sandboxes::Engine.inside_storage_root?(clean)

      system("git", "-C", checkout_path.to_s, "worktree", "remove", "--force", clean.to_s, out: File::NULL, err: File::NULL)
      FileUtils.rm_rf(clean)
    end

    def origin_url
      output, status = Open3.capture2("git", "-C", checkout_path.to_s, "remote", "get-url", "origin")
      status.success? ? output.strip.presence : nil
    end

    def default_ref
      output, status = Open3.capture2("git", "-C", checkout_path.to_s, "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD")
      return output.strip.sub("refs/remotes/", "") if status.success? && output.strip.present?

      "HEAD"
    end

    def machine_name
      "#{@project&.key.presence || "project-#{@project&.id}"} machine"
    end

    def volume_name
      @project ? "xmode_proj_#{@project.id}" : nil
    end

    def machine_root
      Rails.root.join("storage", "project_machines", @project.id.to_s)
    end

    def inside_machine_storage?(path)
      root = Rails.root.join("storage", "project_machines").cleanpath
      Pathname.new(path.to_s).cleanpath.to_s.start_with?("#{root}/")
    end
  end
end
