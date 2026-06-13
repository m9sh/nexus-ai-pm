require "open3"
require "shellwords"
require "json"

module CodexCloud
  # Thin, isolated wrapper over the `codex cloud` retrieval surface (task status +
  # transcript + diff). The exact subcommands vary by Codex CLI version and cannot be
  # verified in this environment, so the invocation is overridable via
  # CODEX_CLOUD_STATUS_COMMAND (a format string with %{task_id} / %{env}) and the
  # parser is defensive about field names. CodexCloud::Poller depends only on the
  # Result contract below, so the CLI specifics can be corrected on the deploy host
  # without touching the polling loop.
  class Client
    Result = Struct.new(:state, :transcript, :diff, :raw, keyword_init: true) do
      def running?
        state == "running"
      end
    end

    def self.status(task_id, environment_id: nil)
      new.status(task_id, environment_id: environment_id)
    end

    def status(task_id, environment_id: nil)
      stdout, stderr, ok = capture(status_command(task_id, environment_id))
      return Result.new(state: "unknown", raw: stderr.presence) unless ok

      parse(stdout)
    end

    private

    def status_command(task_id, environment_id)
      template = ENV["CODEX_CLOUD_STATUS_COMMAND"].presence
      return Shellwords.split(format(template, task_id: task_id, env: environment_id.to_s)) if template

      command = [ "codex", "cloud", "status", task_id.to_s, "--json" ]
      command += [ "--env", environment_id.to_s ] if environment_id.present?
      command
    end

    def capture(command)
      out, err, status = Open3.capture3(*command)
      [ out, err, status.success? ]
    rescue Errno::ENOENT
      [ "", "Codex CLI is not installed or not available on PATH", false ]
    rescue StandardError => e
      [ "", "#{e.class}: #{e.message}", false ]
    end

    def parse(stdout)
      data = parse_json(stdout)
      return Result.new(state: "unknown", transcript: stdout.presence, raw: stdout) unless data.is_a?(Hash)

      Result.new(
        state: normalize_state(data["state"] || data["status"] || data.dig("task", "status")),
        transcript: data["transcript"] || data["output"] || data.dig("result", "message"),
        diff: data["diff"] || data["patch"] || data.dig("result", "diff"),
        raw: data
      )
    end

    def parse_json(stdout)
      JSON.parse(stdout)
    rescue JSON::ParserError
      nil
    end

    def normalize_state(value)
      normalized = value.to_s.downcase
      return "running" if normalized.in?(%w[running queued pending in_progress started])
      return "completed" if normalized.in?(%w[completed succeeded success done finished])
      return "failed" if normalized.in?(%w[failed error errored cancelled canceled])

      "unknown"
    end
  end
end
