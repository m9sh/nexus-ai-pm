module Runners
  class LocalShell
    require "shellwords"

    class TimeoutError < StandardError; end

    def self.call(step)
      new(step).call
    end

    def initialize(step)
      @step = step
      @run = step.pipeline_run
      @action = step.action_definition
    end

    def call
      session = sandbox_session
      session.update!(
        status: "running",
        started_at: Time.current,
        worktree_path: sandbox_dir.to_s,
        metadata: session.metadata.merge(
          "action_key" => @action.key,
          "sandbox_kind" => sandbox_kind,
          "runner_mode" => execution_environment.runner_mode,
          "docker_image" => execution_environment.docker_image,
          "cloud_worker" => execution_environment.cloud_worker?
        )
      )

      if @run.workspace.demo? && !real_sandbox_in_demo?
        artifact_dir.mkpath
        sandbox_dir.mkpath
        sandbox_dir.join("README.md").write("xmode demo sandbox for run #{@run.id}, step #{@step.id}\n")
        sandbox_dir.join("agent-notes.md").write(<<~MARKDOWN)
          # #{@step.name}

          This demo sandbox mirrors the files an agent would inspect or produce while running #{@action.key}.
          Real non-demo runs use the same storage boundary and record command output as artifacts.
        MARKDOWN
        output = Demo::AgentSimulator.call(@step)
        session.update!(status: "ready", finished_at: Time.current)
        return output
      end

      command = @action.defaults["command"].presence || @step.input_json["command"].presence || "pwd"
      execution_command = execution_command_for(command)
      session.update!(metadata: session.metadata.merge("command" => execution_command, "sandbox_command" => command))
      artifact_dir.mkpath
      sandbox_dir.mkpath
      @run.append_log("#{sandbox_label} prepared at #{sandbox_dir}", step: @step)
      @run.append_log(agent_command_template.present? ? "Sandbox command: #{command}" : "Command: #{command}", step: @step)
      @run.append_log("Agent command: #{execution_command}", step: @step) if agent_command_template.present?

      prepare_repository
      prepare_agent_instruction!(command)
      output = execute(execution_command)
      artifact_path = artifact_dir.join("output.json")
      artifact_path.write(JSON.pretty_generate(output))
      record_artifact("output.json", artifact_path, "application/json")
      ChangeRequests::Builder.call(@run, @step) if @action.key == "open-change-request"
      session.update!(status: "ready", finished_at: Time.current)
      output
    rescue => e
      sandbox_session.update!(status: "failed", finished_at: Time.current, metadata: sandbox_session.metadata.merge("error" => e.message))
      raise
    end

    private

    def sandbox_session
      @sandbox_session ||= @run.sandbox_sessions.find_or_create_by!(action_run_step: @step, kind: sandbox_kind) do |session|
        session.workspace = @run.workspace
        session.project = @run.project
        session.execution_environment = execution_environment
        session.status = "provisioning"
        session.expires_at = 24.hours.from_now
      end
    end

    def execution_environment
      @execution_environment ||= @run.workspace.execution_environments.find_or_create_by!(
        project: @run.project,
        kind: "ephemeral_sandbox",
        name: @run.project ? "#{@run.project.key} sandbox" : "Workspace sandbox"
      ) do |environment|
        environment.status = "ready"
        environment.metadata = default_environment_metadata
      end.tap do |environment|
        environment.update!(
          last_used_at: Time.current,
          metadata: default_environment_metadata.merge(environment.metadata.to_h).merge(action_environment_metadata)
        )
      end
    end

    def default_environment_metadata
      ExecutionEnvironment.default_metadata_for(@run.project)
    end

    def action_environment_metadata
      @action.runtime_config.slice("runner_mode", "docker_image", "language", "framework", "sandbox_kind").compact_blank
    end

    def sandbox_kind
      @action.runtime_config["sandbox_kind"].presence_in(SandboxSession::KINDS) || "docker_worktree"
    end

    def artifact_dir
      Rails.root.join("storage", "runs", @run.id.to_s, @step.id.to_s)
    end

    def sandbox_dir
      @sandbox_dir ||= @run.project&.repository_url.present? ? shared_sandbox_dir : artifact_dir.join("sandbox")
    end

    def shared_sandbox_dir
      Rails.root.join("storage", "runs", @run.id.to_s, "worktree")
    end

    def prepare_repository
      repo_url = @run.project&.repository_url.presence
      if repo_url
        if reusable_repository_worktree?(repo_url)
          @run.append_log("Reusing repository sandbox worktree", step: @step)
        elsif Sandboxes::ProjectMachine.enabled? && @run.project
          prepare_repository_from_machine(repo_url)
        else
          reset_sandbox_dir!
          cloned = system("git", "clone", "--depth", "1", repo_url, sandbox_dir.to_s, out: File::NULL, err: File::NULL)
          raise "Repository clone failed for #{repo_url}" unless cloned

          @run.append_log("Repository cloned into sandbox", step: @step)
        end
      else
        sandbox_dir.join("README.md").write("xmode run #{@run.id} sandbox\n")
        @run.append_log("No repository URL configured; using empty sandbox", step: @step)
      end
    end

    def prepare_repository_from_machine(repo_url)
      machine = Sandboxes::ProjectMachine.for(workspace: @run.workspace, project: @run.project)
      machine.ensure_checkout!(repo_url: repo_url)
      machine.add_worktree!(target_path: sandbox_dir)
      @run.append_log("Prepared run worktree from the warm project machine", step: @step)
    end

    def reusable_repository_worktree?(repo_url)
      sandbox_dir.join(".git").exist? &&
        previous_sandbox_session_for_worktree? &&
        repository_origin_url == repo_url.to_s
    end

    def previous_sandbox_session_for_worktree?
      @run.sandbox_sessions
        .where.not(action_run_step_id: @step.id)
        .exists?(worktree_path: sandbox_dir.to_s)
    end

    def repository_origin_url
      require "open3"

      output, status = Open3.capture2("git", "remote", "get-url", "origin", chdir: sandbox_dir.to_s)
      return unless status.success?

      output.strip.presence
    end

    def prepare_agent_instruction!(command)
      return unless agent_instruction_enabled?

      instruction_path = sandbox_dir.join(".xmode", "plan.md")
      FileUtils.mkdir_p(instruction_path.dirname)
      instruction = agent_instruction_markdown(command)
      instruction_path.write(instruction)
      exclude_agent_instruction_from_diff

      artifact_path = artifact_dir.join("agent-instruction.md")
      artifact_path.write(instruction)
      record_artifact("agent-instruction.md", artifact_path, "text/markdown")

      sandbox_session.update!(
        metadata: sandbox_session.metadata.merge(
          agent_instruction_metadata
        )
      )
      @run.append_log("Agent instruction prepared from the approved model plan", step: @step)
    end

    def agent_instruction_metadata
      metadata = {
        "agent_instruction_path" => ".xmode/plan.md",
        "agent_instruction_artifact" => "agent-instruction.md",
        "agent_command_template" => agent_command_template
      }.compact
      return metadata if @run.workspace.demo?

      metadata.merge("agent_model" => configured_agent_model)
    end

    def agent_instruction_enabled?
      execution_environment.cloud_worker? || agent_command_template.present?
    end

    def agent_instruction_markdown(command)
      <<~MARKDOWN
        # xmode Cloud Sandbox Instruction

        ## Objective

        #{agent_objective}

        ## Approved Plan Context

        #{agent_plan_context}

        ## Sandbox Command

        ```sh
        #{command}
        ```

        ## Execution Boundary

        - Run inside this cloud sandbox worktree only.
        - Do not mutate the user's local checkout.
        - Do not push to GitHub/GitLab or create provider Pull Requests from the sandbox unless explicit provider credentials are available.
        - Capture stdout, stderr, changed files, and diff evidence.
        - Leave code-changing output as local branch, commit, changed-file evidence, and patch artifacts so xmode can package the reviewed Change Request.

        #{agent_model_section}
      MARKDOWN
    end

    def agent_model_section
      return "## Demo Mode\n\n- Model access disabled; this instruction is deterministic demo evidence." if @run.workspace.demo?

      <<~MARKDOWN
        ## Model

        - Model: #{configured_agent_model}
        - Template: #{@action.runtime_config["agent_command_template"].presence || "direct command execution"}
      MARKDOWN
    end

    def agent_objective
      @step.input_json["objective"].presence ||
        @run.input_context["objective"].presence ||
        "Complete #{@step.name}."
    end

    def agent_plan_context
      sections = previous_step_plan_context
      notes = Array(@run.input_context["run_notes"]).filter_map { |note| note["content"].presence || note[:content].presence }
      sections << "Operator revision notes:\n\n#{notes.map { |note| "- #{note}" }.join("\n")}" if notes.any?
      sections.presence&.join("\n\n") || "No prior model plan was recorded. Use the objective and command boundary."
    end

    def previous_step_plan_context
      @run.action_run_steps.where("position < ?", @step.position || 0).order(:position).filter_map do |step|
        output = step.output_json.to_h
        summary = output["summary"].presence
        plan = output["plan"].presence
        next if summary.blank? && plan.blank?

        <<~MARKDOWN.strip
          ### #{step.name}

          #{summary}

          #{plan}
        MARKDOWN
      end
    end

    def configured_agent_model
      @action.runtime_config["agent_model"].presence ||
        (CodexSession.default_model("local_cli") if agent_command_template.present?) ||
        @run.workspace.code_model_profiles.active.find_by(default_profile: true)&.model ||
        ENV.fetch("LOCAL_MODEL_NAME", "qwen3-coder:30b")
    end

    def agent_command_template
      @action.runtime_config["agent_command_template"].presence
    end

    def execution_command_for(command)
      return command if agent_command_template.blank?

      agent_command_template
        .gsub("${XMODE_CODE_MODEL:-configured-profile}", Shellwords.escape(configured_agent_model))
        .gsub("${XMODE_CODE_MODEL}", Shellwords.escape(configured_agent_model))
        .gsub("${XMODE_AGENT_INSTRUCTION}", Shellwords.escape(".xmode/plan.md"))
        .gsub("${XMODE_SANDBOX_COMMAND}", Shellwords.escape(command.to_s))
    end

    def exclude_agent_instruction_from_diff
      exclude_path = sandbox_dir.join(".git", "info", "exclude")
      return unless exclude_path.file?

      existing = exclude_path.read
      return if existing.lines.map(&:strip).include?(".xmode/")

      File.open(exclude_path, "a") { |file| file.write("\n.xmode/\n") }
    end

    def reset_sandbox_dir!
      raise "Refusing to reset sandbox outside storage" unless Sandboxes::Engine.inside_storage_root?(sandbox_dir)

      FileUtils.rm_rf(sandbox_dir.cleanpath)
    end

    def real_sandbox_in_demo?
      ActiveModel::Type::Boolean.new.cast(@step.input_json["real_sandbox_in_demo"]) ||
        ActiveModel::Type::Boolean.new.cast(@action.runtime_config["real_sandbox_in_demo"])
    end

    def execute(command)
      require "open3"
      require "timeout"

      stdout = +""
      stderr = +""
      status = nil
      Timeout.timeout(@action.timeout_seconds) do
        stdout, stderr, status = execute_command(command)
      end
      artifact_dir.join("stdout.log").write(stdout)
      artifact_dir.join("stderr.log").write(stderr)
      @run.append_log(stdout.lines.last.to_s.presence || "Command produced no stdout", step: @step)
      @run.append_log(stderr.lines.last.to_s, level: "warn", step: @step) if stderr.present?
      record_command_artifacts
      sandbox_changes = capture_sandbox_changes
      output = {
        "summary" => status.success? ? "Command completed" : "Command failed",
        "status" => status.success? ? "completed" : "failed",
        "command" => command,
        "exit_status" => status.exitstatus,
        "changed_files" => sandbox_changes.fetch(:changed_files),
        "changed_files_count" => sandbox_changes.fetch(:changed_files).size,
        "diff_artifact" => sandbox_changes.fetch(:diff_artifact),
        "changed_files_artifact" => sandbox_changes.fetch(:changed_files_artifact)
      }
      provider_usage = extract_provider_usage(stdout, stderr)
      output["provider_usage"] = provider_usage if provider_usage.present?
      output.merge!(planning_output(stdout)) if status.success? && planning_action? && stdout.strip.present?
      output
    rescue Timeout::Error
      raise TimeoutError, "Action timed out after #{@action.timeout_seconds} seconds"
    end

    def planning_action?
      @action.category == "planning" || @action.key.to_s.include?("plan")
    end

    def planning_output(stdout)
      plan = stdout.to_s.strip

      {
        "summary" => plan_summary(plan),
        "status" => "planned",
        "plan" => plan,
        "provider" => agent_command_template.present? ? "codex_cli" : "local_shell",
        "provider_mode" => execution_environment.runner_mode,
        "model" => agent_command_template.present? ? configured_agent_model : nil,
        "next_steps" => [
          "Review the generated plan.",
          "Approve to continue or revise before code-changing work starts."
        ],
        "acceptance_checks" => [
          "The plan names the intended dependency or code changes.",
          "The plan defines verification commands and evidence to capture.",
          "Code-changing work continues only inside the sandbox and opens a Change Request."
        ]
      }.compact
    end

    def plan_summary(plan)
      plan.lines.map(&:strip).find(&:present?)&.delete_suffix(":").presence || "Generated plan"
    end

    def execute_command(command)
      Sandboxes::Engine.for(execution_environment).exec(
        command: command,
        worktree_path: sandbox_dir,
        unbundle: true,
        log_cloud_worker: true,
        on_docker_missing: :raise,
        run: @run,
        step: @step
      )
    end

    def extract_provider_usage(*streams)
      streams.filter_map { |stream| usage_from_stream(stream) }.first
    end

    def usage_from_stream(stream)
      stream.to_s.lines.filter_map do |line|
        parsed = JSON.parse(line)
        usage_from_payload(parsed)
      rescue JSON::ParserError
        nil
      end.last
    end

    def usage_from_payload(payload)
      payload = payload.to_h.deep_stringify_keys
      usage = payload["provider_usage"].presence ||
        payload["token_usage"].presence ||
        payload["usage"].presence ||
        payload.dig("message", "usage").presence ||
        payload.dig("item", "usage").presence
      return usage if usage.present?

      direct_usage_payload?(payload) ? payload.slice(*usage_keys) : nil
    end

    def direct_usage_payload?(payload)
      usage_keys.any? { |key| payload.key?(key) }
    end

    def usage_keys
      %w[
        input_tokens prompt_tokens prompt_eval_count input_token_count
        output_tokens completion_tokens eval_count output_token_count
        total_tokens total_token_count cached_tokens cached_input_tokens input_cached_tokens total_duration
      ]
    end

    def sandbox_label
      execution_environment.cloud_worker? ? "Cloud sandbox" : "Local shell sandbox"
    end

    def record_command_artifacts
      stdout_path = artifact_dir.join("stdout.log")
      stderr_path = artifact_dir.join("stderr.log")
      record_artifact("stdout.log", stdout_path, "text/plain") if stdout_path.file?
      record_artifact("stderr.log", stderr_path, "text/plain") if stderr_path.file?
    end

    def capture_sandbox_changes
      return { changed_files: [], changed_files_artifact: nil, diff_artifact: nil } unless sandbox_dir.join(".git").directory?

      changed_files = git_status_entries
      changed_files_artifact = write_changed_files_artifact(changed_files)
      diff_artifact = write_diff_artifact if changed_files.any?

      {
        changed_files: changed_files,
        changed_files_artifact: changed_files_artifact,
        diff_artifact: diff_artifact
      }
    end

    def git_status_entries
      output, = Open3.capture2("git", "status", "--short", chdir: sandbox_dir.to_s)
      output.lines.flat_map do |line|
        status = line[0, 2].to_s
        path = line[3..]&.strip
        next [] if path.blank?

        if status.strip == "??" && path.end_with?("/")
          untracked_files_in(path).map { |file_path| { "status" => "??", "path" => file_path } }
        else
          [ { "status" => status.strip.presence || status, "path" => path } ]
        end
      end
    end

    def untracked_files_in(path)
      output, = Open3.capture2("git", "ls-files", "--others", "--exclude-standard", "--", path, chdir: sandbox_dir.to_s)
      output.lines.map(&:strip).reject(&:blank?)
    end

    def write_changed_files_artifact(changed_files)
      path = artifact_dir.join("changed-files.json")
      path.write(JSON.pretty_generate(changed_files))
      record_artifact("changed-files.json", path, "application/json")
      "changed-files.json"
    end

    def write_diff_artifact
      system("git", "add", "--intent-to-add", ".", chdir: sandbox_dir.to_s, out: File::NULL, err: File::NULL)
      diff, = Open3.capture2("git", "diff", "--", ".", chdir: sandbox_dir.to_s)
      path = artifact_dir.join("sandbox-diff.patch")
      path.write(diff)
      record_artifact("sandbox-diff.patch", path, "text/x-patch")
      "sandbox-diff.patch"
    end

    def record_artifact(name, path, content_type)
      @run.run_artifacts.find_or_initialize_by(action_run_step: @step, name: name).tap do |artifact|
        artifact.path = path.to_s
        artifact.content_type = content_type
        artifact.byte_size = path.size
        artifact.save!
      end
    end
  end
end
