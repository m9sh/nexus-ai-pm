class SandboxReaperJob < ApplicationJob
  queue_as :default

  def perform
    Sandboxes::Reaper.call
  end
end
