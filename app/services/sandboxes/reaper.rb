module Sandboxes
  # Tears down sandbox sessions whose lifetime has ended: marks expired sessions
  # destroyed, removes any container/volume through the execution engine, and
  # reclaims the worktree checkout from disk. Artifacts (logs, diffs, change-request
  # packages) live in the per-step run directory, not the worktree, so they are left
  # intact as audit evidence. Runs on a schedule (SandboxReaperJob) and is also
  # invoked synchronously by SandboxSession#stop!.
  class Reaper < ApplicationService
    def self.call(now: Time.current)
      new(now: now).call
    end

    def self.cleanup(session, keep_volume: false)
      new.cleanup(session, keep_volume: keep_volume)
    end

    def initialize(now: Time.current)
      @now = now
    end

    def call
      self.class.success(
        expired_reaped: reap_expired,
        worktrees_reclaimed: sweep_reclaimable
      )
    end

    # Teardown for a single session. Defensive: never raises into callers (stop!).
    def cleanup(session, keep_volume: false)
      Sandboxes::Engine.for(session.execution_environment).destroy(session, keep_volume: keep_volume)
      gc_worktree(session)
    rescue StandardError => e
      Rails.logger.warn("[Sandboxes::Reaper] cleanup failed for sandbox_session=#{session.id}: #{e.class}: #{e.message}")
      nil
    end

    private

    def reap_expired
      reaped = 0
      SandboxSession.open.where.not(expires_at: nil).where(expires_at: ..@now).find_each do |session|
        session.update!(
          status: "destroyed",
          finished_at: session.finished_at || @now,
          metadata: session.metadata.to_h.merge("reaped_at" => @now.iso8601, "reaped_reason" => "expired")
        )
        cleanup(session)
        reaped += 1
      end
      reaped
    end

    # Safety net: destroyed sessions whose worktree checkout is still on disk
    # (destroyed before this feature shipped, or a prior cleanup that failed).
    def sweep_reclaimable
      reclaimed = 0
      SandboxSession.where(status: "destroyed").where.not(worktree_path: [ nil, "" ]).find_each do |session|
        next unless worktree_present?(session)

        cleanup(session)
        reclaimed += 1 unless worktree_present?(session)
      end
      reclaimed
    end

    def gc_worktree(session)
      path = session.worktree_path.to_s
      return if path.blank?
      return unless Sandboxes::Engine.inside_storage_root?(path)
      return if other_open_session_sharing?(session, path)
      return unless File.directory?(path)

      FileUtils.rm_rf(Pathname.new(path).cleanpath)
      session.update!(metadata: session.metadata.to_h.merge("worktree_reclaimed_at" => @now.iso8601))
    end

    def other_open_session_sharing?(session, path)
      SandboxSession.open.where(worktree_path: path).where.not(id: session.id).exists?
    end

    def worktree_present?(session)
      path = session.worktree_path.to_s
      path.present? && Sandboxes::Engine.inside_storage_root?(path) && File.directory?(path)
    end
  end
end
