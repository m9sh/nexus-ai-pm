require "open3"
require "timeout"
require "fileutils"
require "pathname"

module CodexSdk
  class Runner
    Response = Struct.new(:content, :cloud_task_id, :metadata, :duration_ms, keyword_init: true)
    DEFAULT_DOCKER_IMAGE = "ghcr.io/veas-org/xmode:latest"
    DEFAULT_CLOUD_PROMPT_MAX_BYTES = 120_000

    class Error < StandardError; end

    def self.call(message, &progress)
      new(message, progress: progress).call
    end

    def initialize(message, progress: nil)
      @message = message
      @session = message.codex_session
      @progress = progress
      @last_progress_at = nil
    end

    def call
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = case @session.runtime
      when "model_profile" then model_profile_response
      when "cloud_subscription" then cloud_subscription_response
      when "docker_cli" then docker_cli_response
      when "local_cli" then local_cli_response
      when "claude_cli" then claude_cli_response
      when "claude_docker_cli" then claude_docker_cli_response
      when "mock" then mock_response
      else raise Error, "Unsupported AI session runtime: #{@session.runtime}"
      end
      response.duration_ms = elapsed_ms(started_at)
      response
    end

    private

    def model_profile_response
      profile = @session.code_model_profile
      raise Error, "Model profile is not configured for this session" if profile.blank?
      raise Error, "#{profile.name} is not runnable" unless profile.runnable?

      provider_response = Providers::CodeModelClient.call_profile(
        profile,
        messages: model_profile_messages,
        response_format: nil
      )

      Response.new(
        content: provider_response.content,
        metadata: {
          "runtime" => "model_profile",
          "provider" => provider_response.provider,
          "model" => provider_response.model,
          "code_model_profile_id" => profile.id,
          "code_model_profile_name" => profile.name,
          "provider_response_id" => provider_response.response_id,
          "provider_usage" => provider_response.usage
        }.compact
      )
    rescue Providers::CodeModelClient::Error => e
      raise Error, e.message
    end

    def model_profile_messages
      [
        {
          role: "system",
          content: <<~PROMPT.squish
            You are xmode's workspace AI session. Answer with clear implementation guidance,
            preserve the release boundary, and do not claim files changed unless the session
            actually ran commands or the user supplied evidence.
          PROMPT
        },
        {
          role: "user",
          content: prompt
        }
      ]
    end

    def cloud_subscription_response
      raise Error, "Codex Cloud environment is not configured. Set CODEX_CLOUD_ENV_ID or provide a session environment." if @session.cloud_environment_id.blank?

      command = [
        "codex",
        "cloud",
        "exec",
        "--env",
        @session.cloud_environment_id
      ]
      command += [ "--branch", @session.branch ] if @session.branch.present?
      command << cloud_prompt

      stdout, stderr, status = capture_command(command)
      raise Error, command_error("Codex Cloud task submission failed", stderr, stdout) unless status.success?

      task_id = extract_cloud_task_id(stdout) || extract_cloud_task_id(stderr)
      content = [
        "Submitted Codex Cloud task#{task_id.present? ? " #{task_id}" : ""}.",
        stdout.presence,
        stderr.presence
      ].compact.join("\n\n")

      Response.new(
        content: content,
        cloud_task_id: task_id,
        metadata: {
          "runtime" => "cloud_subscription",
          "command" => command_without_prompt(command),
          "stdout" => stdout,
          "stderr" => stderr
        }.compact
      )
    end

    def local_cli_response
      command = codex_exec_command

      stdout, stderr, status = if @progress
        stream_command(command, stdin_data: prompt)
      else
        capture_command(command, stdin_data: prompt)
      end
      raise Error, command_error("Codex CLI session failed", stderr, stdout) unless status.success?

      cli_response(command, stdout, stderr, "local_cli")
    end

    def docker_cli_response
      container_name = docker_container_name
      command = docker_cli_command(container_name)
      completed = false

      stdout, stderr, status = if @progress
        stream_command(command, stdin_data: prompt)
      else
        capture_command(command, stdin_data: prompt)
      end
      completed = true
      raise Error, command_error("Codex Docker CLI session failed", stderr, stdout) unless status.success?

      cli_response(command, stdout, stderr, "docker_cli")
    ensure
      cleanup_docker_container(container_name) if container_name.present? && !completed
    end

    def claude_cli_response
      command = claude_exec_command

      stdout, stderr, status = capture_command(command, stdin_data: prompt)
      raise Error, command_error("Claude Code CLI session failed", stderr, stdout) unless status.success?

      claude_response(command, stdout, stderr, "claude_cli")
    end

    def claude_docker_cli_response
      container_name = claude_docker_container_name
      command = claude_docker_cli_command(container_name)
      completed = false

      stdout, stderr, status = capture_command(command, stdin_data: prompt)
      completed = true
      raise Error, command_error("Claude Code Docker CLI session failed", stderr, stdout) unless status.success?

      claude_response(command, stdout, stderr, "claude_docker_cli")
    ensure
      cleanup_docker_container(container_name) if container_name.present? && !completed
    end

    # Claude Code is invoked headless: the prompt is piped on stdin (`-p` reads
    # stdin for pipes), `--output-format json` returns a single result object,
    # and the working directory is the session sandbox (set via chdir for the
    # host runtime and --workdir for the container).
    def claude_exec_command(docker_sandbox: false)
      command = [
        "claude",
        "-p",
        "--output-format",
        "json",
        "--model",
        @session.model
      ]
      command += if docker_sandbox
        # The container is the sandbox, so skip interactive permission prompts.
        [ "--permission-mode", "bypassPermissions", "--dangerously-skip-permissions" ]
      else
        [ "--permission-mode", claude_host_permission_mode ]
      end
      command
    end

    def claude_host_permission_mode
      @session.sandbox_mode == "read-only" ? "default" : "acceptEdits"
    end

    def claude_docker_cli_command(container_name)
      [
        "docker",
        "run",
        "--interactive",
        "--rm",
        "--name",
        container_name,
        "--network",
        ENV.fetch("CLAUDE_DOCKER_NETWORK", "bridge"),
        "--cpus",
        ENV.fetch("CLAUDE_DOCKER_CPUS", "2"),
        "--memory",
        ENV.fetch("CLAUDE_DOCKER_MEMORY", "4g"),
        "--pids-limit",
        ENV.fetch("CLAUDE_DOCKER_PIDS_LIMIT", "512"),
        "--tmpfs",
        "/tmp:rw,exec,nosuid,size=#{ENV.fetch("CLAUDE_DOCKER_TMPFS_SIZE", "1g")}",
        "--volume",
        "#{ENV.fetch("CLAUDE_DOCKER_STORAGE_VOLUME", "xmode_storage")}:/rails/storage",
        "--volume",
        "#{ENV.fetch("CLAUDE_DOCKER_AUTH_VOLUME", "xmode_claude")}:/claude-auth:ro",
        "--env",
        "CLAUDE_CONFIG_DIR=/home/rails/.claude",
        *claude_credential_env_args,
        "--workdir",
        session_working_directory.to_s,
        claude_docker_runtime_image,
        "bash",
        "/rails/bin/claude-docker-runner",
        *claude_exec_command(docker_sandbox: true)
      ]
    end

    # Pass credentials through by name (not value) so secrets never land in the
    # process table. Both auth modes are supported: ANTHROPIC_API_KEY (BYOK) and
    # CLAUDE_CODE_OAUTH_TOKEN (subscription); the auth volume covers OAuth creds.
    def claude_credential_env_args
      %w[ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN ANTHROPIC_BASE_URL ANTHROPIC_MODEL].flat_map do |var|
        ENV[var].present? ? [ "--env", var ] : []
      end
    end

    def claude_docker_runtime_image
      ENV.fetch("CLAUDE_DOCKER_IMAGE", docker_runtime_image)
    end

    def claude_docker_container_name
      "xmode-claude-#{@message.id}"
    end

    def claude_response(command, stdout, stderr, runtime)
      parsed = parse_claude_result(stdout)
      Response.new(
        content: claude_content(parsed, stdout, stderr),
        metadata: {
          "runtime" => runtime,
          "command" => command,
          "stdout" => stdout,
          "stderr" => stderr,
          "model" => @session.model,
          "claude_session_id" => (parsed["session_id"] if parsed.is_a?(Hash)),
          "provider_usage" => (parsed["usage"] if parsed.is_a?(Hash)),
          "total_cost_usd" => (parsed["total_cost_usd"] if parsed.is_a?(Hash))
        }.compact
      )
    end

    def parse_claude_result(stdout)
      text = stdout.to_s.strip
      return if text.blank?

      JSON.parse(text)
    rescue JSON::ParserError
      stdout.to_s.lines.reverse_each do |line|
        parsed = begin
          JSON.parse(line)
        rescue JSON::ParserError
          nil
        end
        return parsed if parsed.is_a?(Hash)
      end
      nil
    end

    def claude_content(parsed, stdout, stderr)
      if parsed.is_a?(Hash)
        text = parsed["result"].presence || parsed["content"].presence
        return text if text.present?
        return "Claude session error: #{parsed["error"]}" if parsed["is_error"] && parsed["error"].present?
      end

      stdout.presence || stderr.to_s
    end

    def codex_exec_command(docker_sandbox: false)
      command = [
        "codex",
        "exec",
        "--json",
        "--model",
        @session.model
      ]
      command += if docker_sandbox
        [ "--dangerously-bypass-approvals-and-sandbox" ]
      else
        [ "--sandbox", @session.sandbox_mode ]
      end
      command << "--skip-git-repo-check"
      command << "--ephemeral" if docker_sandbox
      command += [ "-C", session_working_directory ] if session_working_directory.present?
      command << "-"
      command
    end

    # NOTE: this proven storage-volume argv (--volume xmode_storage:/rails/storage)
    # is now mirrored by Sandboxes::Providers::DockerEngine. Converging these agent
    # CLI runtimes onto the shared sandbox engine — so the agent develops *inside*
    # the run's sandbox worktree and its diff flows through ChangeRequests::Builder —
    # is Phase D.
    def docker_cli_command(container_name)
      [
        "docker",
        "run",
        "--interactive",
        "--rm",
        "--name",
        container_name,
        "--network",
        ENV.fetch("CODEX_DOCKER_NETWORK", "bridge"),
        "--cpus",
        ENV.fetch("CODEX_DOCKER_CPUS", "2"),
        "--memory",
        ENV.fetch("CODEX_DOCKER_MEMORY", "4g"),
        "--pids-limit",
        ENV.fetch("CODEX_DOCKER_PIDS_LIMIT", "512"),
        "--tmpfs",
        "/tmp:rw,exec,nosuid,size=#{ENV.fetch("CODEX_DOCKER_TMPFS_SIZE", "1g")}",
        "--volume",
        "#{ENV.fetch("CODEX_DOCKER_STORAGE_VOLUME", "xmode_storage")}:/rails/storage",
        "--volume",
        "#{ENV.fetch("CODEX_DOCKER_AUTH_VOLUME", "xmode_codex")}:/codex-auth:ro",
        "--env",
        "CODEX_HOME=/home/rails/.codex",
        docker_runtime_image,
        "bash",
        "/rails/bin/codex-docker-runner",
        *codex_exec_command(docker_sandbox: true)
      ]
    end

    def cli_response(command, stdout, stderr, runtime)
      Response.new(
        content: local_cli_content(stdout, stderr),
        metadata: {
          "runtime" => runtime,
          "command" => command_without_prompt(command),
          "stdout" => stdout,
          "stderr" => stderr
        }.compact
      )
    end

    def mock_response
      Response.new(
        content: <<~TEXT.squish,
          Codex mock session accepted the instruction and prepared a cloud-task handoff.
          Runtime can be switched to Codex Cloud when CODEX_CLOUD_ENV_ID is configured on the server.
        TEXT
        metadata: {
          "runtime" => "mock",
          "objective" => @session.objective,
          "transcript_messages" => transcript_messages.size
        }
      )
    end

    def capture_command(command, stdin_data: nil)
      timeout_seconds = ENV.fetch("CODEX_SDK_TIMEOUT_SECONDS", 900).to_i
      Timeout.timeout(timeout_seconds) do
        if stdin_data.present?
          Open3.capture3(*command, stdin_data: stdin_data, chdir: command_directory)
        else
          Open3.capture3(*command, chdir: command_directory)
        end
      end
    rescue Errno::ENOENT
      raise Error, missing_command_message(command)
    rescue SystemCallError => e
      raise Error, "Codex command failed to start: #{e.message}"
    rescue Timeout::Error
      raise Error, "Codex command timed out after #{timeout_seconds} seconds"
    end

    def stream_command(command, stdin_data: nil)
      timeout_seconds = ENV.fetch("CODEX_SDK_TIMEOUT_SECONDS", 900).to_i
      stdout_buffer = +""
      stderr_buffer = +""
      wait_thread = nil

      Timeout.timeout(timeout_seconds) do
        Open3.popen3(*command, chdir: command_directory) do |stdin, stdout, stderr, thread|
          wait_thread = thread
          stdin.write(stdin_data) if stdin_data.present?
          stdin.close
          drain_streams(stdout, stderr) do |stream, line|
            if stream == :stdout
              stdout_buffer << line
              publish_progress(stdout_buffer, stderr_buffer, command: command)
            else
              stderr_buffer << line
            end
          end
          status = wait_thread.value
          publish_progress(stdout_buffer, stderr_buffer, command: command, force: true)
          return [ stdout_buffer, stderr_buffer, status ]
        end
      end
    rescue Errno::ENOENT
      raise Error, missing_command_message(command)
    rescue SystemCallError => e
      raise Error, "Codex command failed to start: #{e.message}"
    rescue Timeout::Error
      Process.kill("TERM", wait_thread.pid) if wait_thread&.pid
      raise Error, "Codex command timed out after #{timeout_seconds} seconds"
    rescue Errno::ESRCH
      raise Error, "Codex command timed out after #{timeout_seconds} seconds"
    end

    def drain_streams(stdout, stderr)
      queue = Queue.new
      readers = {
        stdout: Thread.new { stdout.each_line { |line| queue << [ :stdout, line ] }; queue << [ :done, :stdout ] },
        stderr: Thread.new { stderr.each_line { |line| queue << [ :stderr, line ] }; queue << [ :done, :stderr ] }
      }
      completed = 0

      until completed == readers.size
        stream, line = queue.pop
        if stream == :done
          completed += 1
        else
          yield stream, line
        end
      end
    ensure
      readers&.values&.each(&:join)
    end

    def publish_progress(stdout, stderr, command:, force: false)
      return if @progress.blank? || stdout.blank?

      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return if !force && @last_progress_at.present? && (now - @last_progress_at) < 0.75

      @last_progress_at = now
      @progress.call(
        Response.new(
          content: stdout.dup,
          metadata: {
            "runtime" => @session.runtime,
            "command" => command_without_prompt(command),
            "stdout" => stdout.dup,
            "stderr" => stderr.presence
          }.compact
        )
      )
    end

    # The agent develops *inside* the run's sandbox worktree when the session is
    # bound to one (CodexSession#sandbox_session), so its edits land in the same
    # checkout the pipeline captures and packages into a Change Request. Falls back
    # to the session's own working directory (a scratch dir) otherwise.
    def session_working_directory
      @session.sandbox_session&.worktree_path.presence || @session.working_directory
    end

    def command_directory
      directory = session_working_directory.presence || default_command_directory
      FileUtils.mkdir_p(directory) if safe_storage_directory?(directory)
      directory
    end

    def default_command_directory
      cli_runtime? ? CodexSession.default_working_directory : Rails.root.to_s
    end

    def safe_storage_directory?(directory)
      cli_runtime? && Pathname.new(directory).cleanpath.to_s.start_with?("#{Rails.root.join("storage").cleanpath}/")
    end

    def cli_runtime?
      @session.local_cli? || @session.docker_cli? || @session.claude_runtime?
    end

    def prompt
      <<~PROMPT
        # xmode AI Session

        Session: #{@session.id}
        Runtime: #{@session.runtime_label}
        Model: #{@session.model}
        Objective:
        #{@session.objective}

        ## Transcript
        #{transcript}

        ## New Instruction
        #{@message.content}

        Work as a coding assistant for this workspace. Keep code-changing work isolated, explain what changed, and make results reviewable through a Change Request.

        ## Release Boundary

        Do not run `git push`, `gh`, or direct GitHub/GitLab API calls to create remote branches or pull requests unless explicit provider credentials are present in the session environment. Prefer a local branch, local commit, changed-file evidence, and a patch artifact. xmode will push the reviewed branch and open the provider Change Request through its configured integration after operator review.
      PROMPT
    end

    def cloud_prompt
      prompt_text = prompt
      max_bytes = ENV.fetch("CODEX_CLOUD_PROMPT_MAX_BYTES", DEFAULT_CLOUD_PROMPT_MAX_BYTES).to_i
      return prompt_text if prompt_text.bytesize <= max_bytes

      transcript_budget = [ max_bytes - 2_400, 0 ].max
      <<~PROMPT
        # xmode AI Session

        Session: #{@session.id}
        Runtime: #{@session.runtime_label}
        Model: #{@session.model}
        Objective:
        #{@session.objective}

        ## Transcript
        #{trim_to_last_bytes(transcript, transcript_budget)}

        ## New Instruction
        #{@message.content}

        Work as a coding assistant for this workspace. Keep code-changing work isolated, explain what changed, and make results reviewable through a Change Request.

        ## Release Boundary

        Do not run `git push`, `gh`, or direct GitHub/GitLab API calls to create remote branches or pull requests unless explicit provider credentials are present in the session environment. Prefer a local branch, local commit, changed-file evidence, and a patch artifact. xmode will push the reviewed branch and open the provider Change Request through its configured integration after operator review.
      PROMPT
    end

    def transcript
      transcript_messages.map do |message|
        response = message.response.present? ? "\nassistant: #{message.response}" : nil
        "#{message.role}: #{message.content}#{response}"
      end.join("\n\n").presence || "No previous messages."
    end

    def trim_to_last_bytes(text, max_bytes)
      source = text.to_s
      return source if source.bytesize <= max_bytes

      tail = source.byteslice(-max_bytes, max_bytes).to_s.encode("UTF-8", invalid: :replace, undef: :replace)
      "[Earlier transcript omitted to fit the Codex Cloud CLI prompt limit.]\n\n#{tail}"
    end

    def transcript_messages
      @transcript_messages ||= @session.codex_session_messages.chronological.where.not(id: @message.id)
    end

    def extract_cloud_task_id(output)
      text = output.to_s
      return if text.blank?

      if json_object?(text)
        parsed = JSON.parse(text)
        return parsed["id"].presence || parsed["task_id"].presence || parsed.dig("task", "id").presence
      end

      text[/\b(?:task|ctask|codex_task)[_-][A-Za-z0-9_-]+\b/] ||
        text[/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/i]
    rescue JSON::ParserError
      nil
    end

    def extract_last_message(stdout)
      stdout.to_s.lines.filter_map do |line|
        parsed = JSON.parse(line)
        parsed["message"] || parsed["content"] || parsed.dig("item", "text") || parsed.dig("item", "content")
      rescue JSON::ParserError
        nil
      end.last
    end

    def local_cli_content(stdout, stderr)
      return stdout if json_event_stream?(stdout)

      extract_last_message(stdout).presence || stdout.presence || stderr.to_s
    end

    def json_event_stream?(text)
      lines = text.to_s.lines.map(&:strip).reject(&:blank?)
      return false if lines.blank?

      lines.all? do |line|
        parsed = JSON.parse(line)
        parsed.is_a?(Hash) && parsed["type"].present?
      rescue JSON::ParserError
        false
      end
    end

    def json_object?(text)
      text.strip.start_with?("{") && text.strip.end_with?("}")
    end

    def command_without_prompt(command)
      command[0...-1]
    end

    def docker_container_name
      "xmode-codex-#{@message.id}"
    end

    def docker_runtime_image
      ENV.fetch("CODEX_DOCKER_IMAGE", DEFAULT_DOCKER_IMAGE)
    end

    def cleanup_docker_container(container_name)
      Open3.capture3("docker", "rm", "-f", container_name, chdir: Rails.root.to_s)
    rescue StandardError
      nil
    end

    def missing_command_message(command)
      if command.first == "docker"
        "Docker CLI is not installed or is not available on PATH"
      else
        "Codex CLI is not installed or is not available on PATH"
      end
    end

    def command_error(prefix, stderr, stdout)
      detail = stderr.presence || stdout.presence || "no output"
      "#{prefix}: #{detail.to_s.strip}"
    end

    def elapsed_ms(started_at)
      ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1_000).round
    end
  end
end
