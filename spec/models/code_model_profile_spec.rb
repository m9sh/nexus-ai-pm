require "rails_helper"

RSpec.describe CodeModelProfile, type: :model do
  it "creates an internal Ollama default profile only for Ideal Matter" do
    workspace = Workspace.create!(name: "Ideal Matter", slug: "ideal-matter")

    profile = described_class.ensure_default_for(workspace)

    expect(profile).to have_attributes(
      name: "Oracle Qwen",
      provider: "ollama",
      model: "qwen3-coder:30b",
      default_profile: true,
      status: "active"
    )
    expect(described_class.ensure_default_for(workspace)).to eq(profile)
  end

  it "does not create an internal model profile for customer or demo workspaces" do
    customer = Workspace.create!(name: "Customer")
    demo = Workspace.create!(name: "Demo", demo: true)

    expect(described_class.ensure_default_for(customer)).to be_nil
    expect(described_class.ensure_default_for(demo)).to be_nil
    expect(customer.code_model_profiles).to be_empty
    expect(demo.code_model_profiles).to be_empty
  end

  it "keeps one default profile per workspace and stores BYOK keys encrypted" do
    workspace = Workspace.create!(name: "Ideal Matter", slug: "ideal-matter")
    ollama = workspace.code_model_profiles.create!(
      name: "Ollama",
      provider: "ollama",
      model: "qwen3-coder:30b",
      base_url: "http://xmode-ollama:11434",
      default_profile: true
    )
    openai = workspace.code_model_profiles.create!(
      name: "OpenAI",
      provider: "openai",
      model: "gpt-4.1",
      base_url: "https://api.openai.com/v1",
      api_key: "sk-spec",
      default_profile: true
    )

    expect(ollama.reload.default_profile).to be(false)
    expect(openai.reload.default_profile).to be(true)
    expect(openai.api_key).to eq("sk-spec")
    expect(openai.read_attribute_before_type_cast("api_key_ciphertext")).not_to include("sk-spec")
  end

  it "requires customer workspaces to use BYOK profiles" do
    workspace = Workspace.create!(name: "Customer")

    expect {
      workspace.code_model_profiles.create!(
        name: "Ollama",
        provider: "ollama",
        model: "qwen3-coder:30b",
        base_url: "http://xmode-ollama:11434"
      )
    }.to raise_error(ActiveRecord::RecordInvalid, /private runtime is only available to Ideal Matter/)

    expect {
      workspace.code_model_profiles.create!(
        name: "OpenAI",
        provider: "openai",
        model: "gpt-4.1",
        base_url: "https://api.openai.com/v1"
      )
    }.to raise_error(ActiveRecord::RecordInvalid, /Api key is required/)
  end

  it "destroys leftover profiles on a demo workspace without promoting a new default" do
    workspace = Workspace.create!(name: "Ideal Matter", slug: "ideal-matter")
    ollama = workspace.code_model_profiles.create!(
      name: "Ollama",
      provider: "ollama",
      model: "qwen3-coder:30b",
      base_url: "http://xmode-ollama:11434",
      default_profile: true
    )
    openai = workspace.code_model_profiles.create!(
      name: "OpenAI",
      provider: "openai",
      model: "gpt-4.1",
      base_url: "https://api.openai.com/v1",
      api_key: "sk-spec"
    )
    workspace.update_column(:demo, true)

    expect { workspace.code_model_profiles.destroy_all }.not_to raise_error
    expect(workspace.code_model_profiles.reload).to be_empty
    expect { ollama.reload }.to raise_error(ActiveRecord::RecordNotFound)
    expect { openai.reload }.to raise_error(ActiveRecord::RecordNotFound)
  end
end
