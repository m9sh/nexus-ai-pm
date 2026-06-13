module CodexCloud
  # Drives a submitted Codex Cloud task to a terminal state. Without this the
  # cloud_subscription runtime was fire-and-forget: codex cloud exec returned a task
  # id and CodexSessionMessageJob marked the session "ready" immediately, so the one
  # path that genuinely runs in real cloud never returned its result. The poller
  # streams the transcript into the session thread as it progresses and, on success,
  # captures the diff on the message for review (opening the provider Change Request
  # from a cloud result depends on whether the task returns a diff or pushes a branch
  # and is a deploy-verified follow-up).
  class Poller < ApplicationService
    INITIAL_POLL_WAIT = 15.seconds
    MAX_POLL_WAIT = 2.minutes
    MAX_POLL_ATTEMPTS = Integer(ENV.fetch("CODEX_CLOUD_MAX_POLL_ATTEMPTS", "240"))

    def self.call(session, client: Client.new)
      new(session, client: client).call
    end

    def self.poll_wait(attempt)
      [ INITIAL_POLL_WAIT * attempt, MAX_POLL_WAIT ].min
    end

    # Safety net for poll chains that died (process restart, missed retry): re-enqueue
    # a poll for any cloud session still pending with a task id.
    def self.sweep
      CodexSession.where(runtime: "cloud_subscription", status: %w[queued running])
        .where.not(cloud_task_id: [ nil, "" ])
        .find_each { |session| CodexCloudPollJob.perform_later(session.id) }
    end

    def initialize(session, client: Client.new)
      @session = session
      @client = client
    end

    def call
      task_id = @session.cloud_task_id.presence
      return self.class.failure(:no_task) if task_id.blank?

      result = @client.status(task_id, environment_id: @session.cloud_environment_id)
      stream_transcript(result.transcript)

      case result.state
      when "completed" then complete(result)
      when "failed" then mark_failed(result)
      else mark_running(result)
      end
    end

    private

    def mark_running(result)
      @session.update!(metadata: @session.metadata.to_h.merge(
        "cloud_state" => result.state == "unknown" ? "unknown" : "running",
        "cloud_polled_at" => Time.current.iso8601
      ))
      @session.broadcast_thread!
      self.class.success(state: :running)
    end

    def complete(result)
      latest_message&.update!(
        status: "completed",
        response: result.transcript.presence || latest_message.response.presence || "Codex Cloud task completed.",
        finished_at: Time.current,
        metadata: latest_message.metadata.to_h.merge("cloud_diff" => result.diff).compact
      )
      @session.update!(
        status: "ready",
        finished_at: Time.current,
        metadata: @session.metadata.to_h.merge(
          "cloud_state" => "completed",
          "cloud_diff_present" => result.diff.present?,
          "cloud_completed_at" => Time.current.iso8601
        )
      )
      @session.broadcast_thread!
      self.class.success(state: :completed)
    end

    def mark_failed(result)
      error = failure_message(result)
      latest_message&.update!(status: "failed", response: error, finished_at: Time.current)
      @session.update!(
        status: "failed",
        last_error: error,
        finished_at: Time.current,
        metadata: @session.metadata.to_h.merge("cloud_state" => "failed")
      )
      @session.broadcast_thread!
      self.class.success(state: :failed)
    end

    def stream_transcript(transcript)
      return if transcript.blank?
      return unless latest_message && latest_message.response.to_s != transcript.to_s

      latest_message.update!(response: transcript)
      @session.broadcast_thread!
    end

    def failure_message(result)
      raw = result.raw
      detail = raw.is_a?(Hash) ? (raw["error"] || raw["message"] || raw.dig("result", "error")) : raw
      detail.to_s.strip.presence || "Codex Cloud task failed."
    end

    def latest_message
      @latest_message ||= @session.latest_message
    end
  end
end
