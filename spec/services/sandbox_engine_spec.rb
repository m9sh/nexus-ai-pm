require "rails_helper"
require "open3"

RSpec.describe Sandboxes::Engine do
  let(:worktree) { Rails.root.join("storage", "runs", "1", "worktree") }
  let(:ok_status) { instance_double(Process::Status, success?: true, exitstatus: 0) }

  def docker_env(runner_mode: "docker", docker_image: "ghcr.io/acme/agent:1", cloud_worker: false)
    instance_double(ExecutionEnvironment, runner_mode: runner_mode, docker_image: docker_image, cloud_worker?: cloud_worker)
  end

  describe ".for (runner_mode -> adapter)" do
    it "uses the host process for nil, local_worktree, and unconfigured cloud_worker" do
      without_env("XMODE_SANDBOX_DOCKER_HOST", "XMODE_SANDBOX_ENGINE") do
        expect(described_class.for(nil)).to be_a(Sandboxes::Providers::LocalProcess)
        expect(described_class.for(docker_env(runner_mode: "local_worktree"))).to be_a(Sandboxes::Providers::LocalProcess)
        expect(described_class.for(docker_env(runner_mode: "cloud_worker"))).to be_a(Sandboxes::Providers::LocalProcess)
      end
    end

    it "uses the docker engine for runner_mode docker" do
      expect(described_class.for(docker_env(runner_mode: "docker"))).to be_a(Sandboxes::Providers::DockerEngine)
    end

    it "containerizes cloud_worker once a sandbox engine is configured" do
      with_env("XMODE_SANDBOX_ENGINE" => "docker") do
        expect(described_class.for(docker_env(runner_mode: "cloud_worker"))).to be_a(Sandboxes::Providers::DockerEngine)
      end
      with_env("XMODE_SANDBOX_DOCKER_HOST" => "tcp://10.0.0.5:2376") do
        expect(described_class.for(docker_env(runner_mode: "cloud_worker"))).to be_a(Sandboxes::Providers::DockerEngine)
      end
    end
  end

  describe ".inside_storage_root?" do
    it "is true only for paths under storage/runs" do
      expect(described_class.inside_storage_root?(worktree)).to be(true)
      expect(described_class.inside_storage_root?(Rails.root)).to be(false)
      expect(described_class.inside_storage_root?("/etc")).to be(false)
    end
  end

  describe Sandboxes::Providers::LocalProcess do
    it "runs on the host in the worktree" do
      allow(Open3).to receive(:capture3).and_return([ "ok", "", ok_status ])
      out, _err, status = described_class.new.exec(command: "echo hi", worktree_path: worktree)
      expect(out).to eq("ok")
      expect(status.success?).to be(true)
      expect(Open3).to have_received(:capture3).with("echo hi", chdir: worktree.to_s)
    end

    it "wraps the host command in a clean Bundler env when unbundle is true" do
      allow(Open3).to receive(:capture3).and_return([ "ok", "", ok_status ])
      expect(Bundler).to receive(:with_unbundled_env).and_yield
      described_class.new.exec(command: "bundle exec rake", worktree_path: worktree, unbundle: true)
      expect(Open3).to have_received(:capture3).with("bundle exec rake", chdir: worktree.to_s)
    end

    it "appends the cloud-worker log line only when asked and the env is cloud_worker" do
      allow(Open3).to receive(:capture3).and_return([ "ok", "", ok_status ])
      run = instance_double("PipelineRun")
      env = docker_env(runner_mode: "cloud_worker", cloud_worker: true)

      expect(run).to receive(:append_log).with("Cloud worker executing inside the hosted xmode worker container", step: nil)
      described_class.new(env).exec(command: "echo hi", worktree_path: worktree, log_cloud_worker: true, run: run)

      expect(run).not_to receive(:append_log)
      described_class.new(env).exec(command: "echo hi", worktree_path: worktree, log_cloud_worker: false, run: run)
    end
  end

  describe Sandboxes::Providers::DockerEngine do
    let(:env) { docker_env }

    it "bind-mounts the worktree (dev) when no storage volume is configured" do
      without_env("XMODE_SANDBOX_STORAGE_VOLUME", "CODEX_DOCKER_STORAGE_VOLUME") do
        allow(Open3).to receive(:capture3).and_return([ "ok", "", ok_status ])
        described_class.new(env).exec(command: "npm test", worktree_path: worktree)
        expect(Open3).to have_received(:capture3).with(
          "docker", "run", "--rm",
          "-v", "#{worktree}:/workspace",
          "-w", "/workspace",
          "ghcr.io/acme/agent:1", "sh", "-s",
          stdin_data: "npm test"
        )
      end
    end

    it "uses the storage volume + resource limits (prod) when a volume is configured" do
      without_env(
        "XMODE_SANDBOX_CPUS", "XMODE_SANDBOX_MEMORY", "XMODE_SANDBOX_PIDS",
        "XMODE_SANDBOX_TMPFS", "XMODE_SANDBOX_NETWORK", "XMODE_SANDBOX_READONLY_ROOT",
        "CODEX_DOCKER_CPUS", "CODEX_DOCKER_MEMORY", "CODEX_DOCKER_PIDS_LIMIT",
        "CODEX_DOCKER_TMPFS_SIZE", "CODEX_DOCKER_NETWORK"
      ) do
        with_env("XMODE_SANDBOX_STORAGE_VOLUME" => "xmode_storage") do
          allow(Open3).to receive(:capture3).and_return([ "ok", "", ok_status ])
          described_class.new(env).exec(command: "npm test", worktree_path: worktree)
          expect(Open3).to have_received(:capture3).with(
            "docker", "run", "--rm",
            "--cpus", "2",
            "--memory", "4g",
            "--pids-limit", "512",
            "--tmpfs", "/tmp:rw,exec,nosuid,size=1g",
            "--network", "bridge",
            "--cap-drop", "ALL",
            "--security-opt", "no-new-privileges",
            "--volume", "xmode_storage:/rails/storage",
            "-w", worktree.to_s,
            "ghcr.io/acme/agent:1", "sh", "-s",
            stdin_data: "npm test"
          )
        end
      end
    end

    it "adds a read-only root filesystem when XMODE_SANDBOX_READONLY_ROOT is set" do
      without_env("CODEX_DOCKER_STORAGE_VOLUME") do
        with_env("XMODE_SANDBOX_STORAGE_VOLUME" => "xmode_storage", "XMODE_SANDBOX_READONLY_ROOT" => "1") do
          received = nil
          allow(Open3).to receive(:capture3) { |*args, **| received = args; [ "ok", "", ok_status ] }
          described_class.new(env).exec(command: "npm test", worktree_path: worktree)
          expect(received).to include("--read-only")
        end
      end
    end

    it "raises on missing docker when on_docker_missing is :raise" do
      allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT)
      expect do
        described_class.new(env).exec(command: "npm test", worktree_path: worktree, on_docker_missing: :raise)
      end.to raise_error(/docker is not available/)
    end

    it "captures a failed status on missing docker when on_docker_missing is :capture" do
      allow(Open3).to receive(:capture3).and_raise(Errno::ENOENT)
      _out, err, status = described_class.new(env).exec(command: "npm test", worktree_path: worktree, on_docker_missing: :capture)
      expect(err).to include("docker is not available")
      expect(status.success?).to be(false)
    end
  end

  def with_env(values)
    previous = values.keys.index_with { |key| ENV[key] }
    values.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end

  def without_env(*keys)
    previous = keys.index_with { |key| ENV[key] }
    keys.each { |key| ENV.delete(key) }
    yield
  ensure
    previous.each { |key, value| value.nil? ? ENV.delete(key) : ENV[key] = value }
  end
end
