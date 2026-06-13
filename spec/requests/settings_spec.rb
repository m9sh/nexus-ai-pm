require "rails_helper"

RSpec.describe "Settings", type: :request do
  it "renders a dedicated settings hub with grouped sections" do
    Demo::PlanetExpressSeeder.call
    workspace = Workspace.find_by!(slug: "planet-express")
    user = User.find_by!(email: Demo::PlanetExpressSeeder::BENDER_EMAIL)

    post login_path, params: { email: user.email, password: Demo::PlanetExpressSeeder::PASSWORD }
    get settings_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Workspace settings")
    expect(response.body).to include("Access control")
    expect(response.body).to include("Single sign-on")
    expect(response.body).to include("Providers, repositories, and webhooks")
    expect(response.body).to include("Code model routing")
    expect(response.body).to include("Disabled for demo")
    expect(response.body).to include("Demo workspaces show deterministic product walkthroughs and cannot run AI models.")
    expect(response.body).not_to include("qwen3-coder:30b")
    expect(response.body).to include("Workspace code models")
    expect(response.body).not_to include("Add provider profile")
    expect(response.body).to include("Repository automation app")
    expect(response.body).to include("Create GitHub App")
    expect(response.body).to include("Runner minutes")
    expect(response.body).to include("Appearance")
    expect(response.body).to include("Toggle theme")
    expect(response.body).to include("Billing portal")
    expect(response.body).to include(workspace.name)

    doc = Nokogiri::HTML(response.body)
    expect(doc.at_css(".settings-shell")).to be_present
    expect(doc.at_css(".settings-nav")).to be_present
    expect(doc.css(".settings-nav-link").map(&:text).join(" ")).to include("Overview", "Workspace", "Members", "Security", "Integrations", "Models", "Billing", "Audit", "Appearance")
    expect(doc.css(".settings-panel").size).to eq(9)
    expect(doc.at_css(%(section#billing.settings-panel))).to be_present
    expect(doc.at_css(%(section#members.settings-panel))).to be_present
    expect(doc.at_css(%(section#security.settings-panel))).to be_present
    expect(doc.at_css(%(section#integrations.settings-panel))).to be_present
    expect(doc.at_css(%(section#models.settings-panel))).to be_present
    expect(doc.at_css(%(form[action="#{code_model_profiles_path}"]))).to be_nil
    expect(doc.at_css(%(form[action="#{github_app_manifest_integrations_path}"]))).to be_present
    expect(doc.css(".settings-list-row").size).to be >= 6
    expect(doc.at_css(%(a.settings-nav-link[href="#{settings_path(section: "overview")}"]))).to be_present
    expect(doc.at_css(%(a.settings-nav-link[href="#{settings_path(section: "billing")}"]))).to be_present
    expect(doc.at_css(".settings-nav-link.is-active")&.text).to include("Overview")
    expect(doc.at_css("section#overview")["hidden"]).to be_nil
    expect(doc.at_css("section#billing").attributes).to have_key("hidden")
    expect(doc.text).not_to include("Settings areas")
    expect(doc.css(".settings-control-grid")).to be_empty
    expect(doc.css(".settings-control-row")).to be_empty
    expect(doc.css(".ops-side")).to be_empty
    expect(doc.at_css(%(a[href="#{settings_path}"][aria-label="Settings"]))).to be_present
    expect(doc.css(".app-sidebar-section").map(&:text)).not_to include("Settings")
  end

  it "lets workspace admins add an OpenAI BYOK code model profile" do
    user = User.create!(name: "Owner", email: "owner-code-model@example.com", password: "password123")
    workspace = Workspace.create!(name: "Spec")
    team = workspace.teams.create!(name: "Engineering", key: "eng")
    workspace.memberships.create!(user: user, team: team, role: "owner")

    post login_path, params: { email: user.email, password: "password123" }
    post code_model_profiles_path,
      params: {
        code_model_profile: {
          name: "OpenAI Production",
          provider: "openai",
          model: "gpt-4.1",
          base_url: "https://api.openai.com/v1",
          api_key: "sk-spec",
          timeout_seconds: 240,
          temperature: 0.1,
          max_tokens: 2048,
          context_window: 16_384,
          default_profile: "1"
        }
      }

    profile = workspace.code_model_profiles.find_by!(name: "OpenAI Production")
    expect(response).to redirect_to(settings_path(section: "models"))
    expect(profile).to have_attributes(
      provider: "openai",
      model: "gpt-4.1",
      base_url: "https://api.openai.com/v1",
      timeout_seconds: 240,
      default_profile: true
    )
    expect(profile.api_key).to eq("sk-spec")
  end
end
