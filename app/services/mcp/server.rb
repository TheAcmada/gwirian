# frozen_string_literal: true

module Mcp
  class Server
    SERVER_NAME = "Gwirian MCP Server"
    SERVER_VERSION = "1.0.0"

    TOOLS = [
      Mcp::Tools::ListProjects,
      Mcp::Tools::GetProject,
      Mcp::Tools::SearchProject,
      Mcp::Tools::ListFeatures,
      Mcp::Tools::GetFeature,
      Mcp::Tools::CreateFeature,
      Mcp::Tools::UpdateFeature,
      Mcp::Tools::DeleteFeature,
      Mcp::Tools::ListScenarios,
      Mcp::Tools::GetScenario,
      Mcp::Tools::CreateScenario,
      Mcp::Tools::UpdateScenario,
      Mcp::Tools::DeleteScenario,
      Mcp::Tools::ListScenarioExecutions,
      Mcp::Tools::GetScenarioExecution,
      Mcp::Tools::CreateScenarioExecution,
      Mcp::Tools::UpdateScenarioExecution,
      Mcp::Tools::DeleteScenarioExecution
    ].freeze

    # Builds a server for a single request. The context carries the authenticated
    # user, so a server must never be shared between requests: Puma threads would
    # overwrite each other's identity.
    def self.build(server_context)
      ::MCP::Server.new(
        name: SERVER_NAME,
        version: SERVER_VERSION,
        tools: TOOLS,
        server_context: server_context
      )
    end
  end
end
