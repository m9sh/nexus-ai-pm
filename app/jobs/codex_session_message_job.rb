class CodexSessionMessageJob < ApplicationJob
  queue_as :default

  def perform(codex_session_message_id)
    message = CodexSessionMessage.find(codex_session_message_id)
    session = message.codex_session

    session.update!(status: "running", started_at: session.started_at || Time.current, last_error: nil)
    message.update!(status: "running", started_at: Time.current)
    broadcast_session(session)

    response = CodexSdk::Runner.call(message) do |progress|
      message.update!(
        response: progress.content,
        metadata: message.metadata.merge(progress.metadata || {})
      )
      broadcast_session(session)
    end

    if session.cloud_subscription? && response.cloud_task_id.present?
      enqueue_cloud_poll(message, session, response)
    else
      finalize_completed(message, session, response)
    end
  rescue CodexSdk::Runner::Error => e
    fail_session!(message, session, e.message)
  rescue StandardError => e
    fail_session!(message, session, "#{e.class}: #{e.message}")
    raise
  end

  private

  def fail_session!(message, session, error_message)
    message&.update!(
      status: "failed",
      response: error_message,
      finished_at: Time.current
    )
    session&.update!(
      status: "failed",
      last_error: error_message,
      finished_at: Time.current
    )
    broadcast_session(session) if session
  end

  def finalize_completed(message, session, response)
    message.update!(
      status: "completed",
      response: response.content,
      metadata: message.metadata.merge(response.metadata || {}),
      duration_ms: response.duration_ms,
      finished_at: Time.current
    )
    session.update!(
      status: "ready",
      cloud_task_id: response.cloud_task_id.presence || session.cloud_task_id,
      metadata: session.metadata.merge("last_runtime" => session.runtime, "last_duration_ms" => response.duration_ms),
      finished_at: Time.current
    )
    broadcast_session(session)
  end

  # Codex Cloud submission is asynchronous: keep the message/session "running",
  # record the task id, and hand off to the poller to drive it to completion.
  def enqueue_cloud_poll(message, session, response)
    message.update!(
      response: response.content,
      metadata: message.metadata.merge(response.metadata || {}),
      duration_ms: response.duration_ms
    )
    session.update!(
      cloud_task_id: response.cloud_task_id,
      metadata: session.metadata.merge("last_runtime" => session.runtime, "cloud_state" => "submitted")
    )
    broadcast_session(session)
    CodexCloudPollJob.set(wait: CodexCloud::Poller::INITIAL_POLL_WAIT).perform_later(session.id)
  end

  def broadcast_session(session)
    session.broadcast_thread!
  end
end
