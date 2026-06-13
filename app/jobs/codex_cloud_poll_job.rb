class CodexCloudPollJob < ApplicationJob
  queue_as :default

  def perform(codex_session_id, attempt: 1)
    session = CodexSession.find_by(id: codex_session_id)
    return if session.nil?
    return unless session.cloud_subscription? && session.pending? && session.cloud_task_id.present?

    result = CodexCloud::Poller.call(session)
    return unless result.success? && result.state == :running
    return if attempt >= CodexCloud::Poller::MAX_POLL_ATTEMPTS

    self.class.set(wait: CodexCloud::Poller.poll_wait(attempt)).perform_later(codex_session_id, attempt: attempt + 1)
  end
end
