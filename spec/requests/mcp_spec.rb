# frozen_string_literal: true

require "rails_helper"

RSpec.describe "MCP endpoint", type: :request do
  def call_tool(name, arguments = {}, token:)
    post "/mcp",
      params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments } }.to_json,
      headers: api_headers(token).merge("Content-Type" => "application/json")
  end

  def tool_result
    JSON.parse(json_response.dig("result", "content", 0, "text"))
  end

  def create_project_tree(workspace, email)
    project = create(:project, workspace: workspace)
    create(:project_member, :administrator, project: project, email: email)
    feature = create(:feature, project: project)
    scenario = create(:scenario, feature: feature)
    execution = create(:scenario_execution, scenario: scenario)
    { project: project, feature: feature, scenario: scenario, execution: execution }
  end

  let(:user) { create(:user) }
  let(:workspace) { create(:workspace) }
  let(:member) { create(:workspace_member, :with_api_token, user: user, workspace: workspace) }
  let(:token) { member.api_token }

  describe "token scope" do
    let(:other_workspace) { create(:workspace) }
    let!(:own) { create_project_tree(workspace, user.email_address) }
    let!(:other) { create_project_tree(other_workspace, user.email_address) }

    before { create(:workspace_member, user: user, workspace: other_workspace, role: "administrator") }

    it "lists only the projects of the token's workspace" do
      call_tool("list_projects", token: token)

      expect(tool_result.map { |p| p["id"] }).to contain_exactly(own[:project].id)
    end

    it "still reads and writes inside the token's workspace" do
      call_tool("get_scenario_execution", { execution_id: own[:execution].id }, token: token)
      expect(tool_result["id"]).to eq(own[:execution].id)

      call_tool("update_feature", { feature_id: own[:feature].id, title: "Renamed" }, token: token)
      expect(own[:feature].reload.title).to eq("Renamed")

      call_tool("create_scenario", { feature_id: own[:feature].id, title: "New scenario" }, token: token)
      expect(own[:feature].scenarios.pluck(:title)).to include("New scenario")
    end

    # The user administers the other project too: only the token's workspace keeps it out of reach.
    {
      "get_project" => ->(t) { { project_id: t[:project].id } },
      "search_project" => ->(t) { { project_id: t[:project].id, query: "feature" } },
      "list_features" => ->(t) { { project_id: t[:project].id } },
      "create_feature" => ->(t) { { project_id: t[:project].id, title: "Intruder" } },
      "get_feature" => ->(t) { { feature_id: t[:feature].id } },
      "update_feature" => ->(t) { { feature_id: t[:feature].id, title: "Intruder" } },
      "delete_feature" => ->(t) { { feature_id: t[:feature].id } },
      "list_scenarios" => ->(t) { { feature_id: t[:feature].id } },
      "create_scenario" => ->(t) { { feature_id: t[:feature].id, title: "Intruder" } },
      "get_scenario" => ->(t) { { scenario_id: t[:scenario].id } },
      "update_scenario" => ->(t) { { scenario_id: t[:scenario].id, title: "Intruder" } },
      "delete_scenario" => ->(t) { { scenario_id: t[:scenario].id } },
      "list_scenario_executions" => ->(t) { { scenario_id: t[:scenario].id } },
      "create_scenario_execution" => ->(t) { { scenario_id: t[:scenario].id, status: "passed", executed_at: "2026-01-01T12:00:00Z" } },
      "get_scenario_execution" => ->(t) { { execution_id: t[:execution].id } },
      "update_scenario_execution" => ->(t) { { execution_id: t[:execution].id, status: "failed" } },
      "delete_scenario_execution" => ->(t) { { execution_id: t[:execution].id } }
    }.each do |tool, arguments|
      it "denies #{tool} on another workspace of the same user" do
        snapshot = -> { [ Feature, Scenario, ScenarioExecution ].map { |model| model.order(:id).map(&:attributes) } }
        before = snapshot.call

        call_tool(tool, arguments.call(other), token: token)

        expect(tool_result.dig("error", "message")).to start_with("Access denied")
        expect(snapshot.call).to eq(before)
      end
    end

    it "covers every tool the server exposes" do
      post "/mcp",
        params: { jsonrpc: "2.0", id: 1, method: "tools/list", params: {} }.to_json,
        headers: api_headers(token).merge("Content-Type" => "application/json")
      exposed = json_response.dig("result", "tools").map { |tool| tool["name"] }
      denied = self.class.examples.filter_map { |example| example.description[/\Adenies (\S+)/, 1] }

      expect(denied + [ "list_projects" ]).to match_array(exposed)
    end
  end

  describe "request identity" do
    it "keeps each request's user when another request starts in between" do
      other_user = create(:user)
      other_token = create(:workspace_member, :with_api_token, user: other_user, workspace: workspace).api_token
      own_project = create_project_tree(workspace, user.email_address)[:project]
      create_project_tree(workspace, other_user.email_address)

      # Runs a full request for the other user between the moment this request
      # sets its context and the moment the gem handles its body.
      interleaved = false
      allow_any_instance_of(MCP::Server).to receive(:handle_json).and_wrap_original do |handle_json, body|
        unless interleaved
          interleaved = true
          ActionDispatch::Integration::Session.new(Rails.application).post "/mcp",
            params: body, headers: api_headers(other_token).merge("Content-Type" => "application/json")
        end
        handle_json.call(body)
      end

      call_tool("list_projects", token: token)

      expect(interleaved).to be(true)
      expect(tool_result.map { |p| p["id"] }).to contain_exactly(own_project.id)
    end
  end

  describe "membership" do
    it "rejects the token once its owner has left the workspace" do
      member.leave!

      call_tool("list_projects", token: token)

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
