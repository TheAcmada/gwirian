# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Workspace member API tokens", type: :request do
  let(:user) { create(:user) }
  let(:workspace) { create(:workspace) }

  def generate_token_as(status)
    member = create(:workspace_member, user: user, workspace: workspace, status: status)
    sign_in_as(user)
    post "/#{workspace.slug}/workspace_members/#{member.id}/generate_api_token"
    member.reload
  end

  it "generates a token for a current member" do
    expect(generate_token_as("current_member")).to be_api_token_valid
  end

  %w[invited left_workspace].each do |status|
    it "does not generate a token when the status is #{status}" do
      expect(generate_token_as(status).api_token).to be_nil
    end
  end
end
