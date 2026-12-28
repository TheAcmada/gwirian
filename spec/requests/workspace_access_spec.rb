# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Web access to a workspace", type: :request do
  let(:user) { create(:user) }
  let(:workspace) { create(:workspace) }
  let!(:member) { create(:workspace_member, user: user, workspace: workspace) }
  let(:project) { create(:project, workspace: workspace, name: "Confidential project") }
  let!(:feature) { create(:feature, project: project, title: "Original title") }
  let!(:scenario) { create(:scenario, feature: feature) }
  let(:base) { "/#{workspace.slug}/projects" }

  before do
    # Project membership outlives workspace membership: it must not grant access by itself.
    create(:project_member, :administrator, project: project, email: user.email_address)
    sign_in_as(user)
  end

  def rename_feature
    patch "#{base}/#{project.id}/features/#{feature.id}", params: { feature: { title: "Changed title" } }
    feature.reload.title
  end

  it "lets a current member read and write" do
    get base
    expect(response.body).to include("Confidential project")
    expect(rename_feature).to eq("Changed title")
  end

  {
    "has left the workspace" => ->(member) { member.leave! },
    "was removed by an administrator" => ->(member) { member.destroy! },
    "has not accepted the invitation" => ->(member) { member.update!(status: "invited") }
  }.each do |situation, change|
    context "when the user #{situation}" do
      before { change.call(member) }

      it "refuses every page that reads the project" do
        [
          base,
          "#{base}/#{project.id}",
          "#{base}/#{project.id}/edit",
          "#{base}/#{project.id}/history",
          "#{base}/#{project.id}/export_bdd",
          "#{base}/#{project.id}/search?q=original",
          "#{base}/#{project.id}/features",
          "#{base}/#{project.id}/features/#{feature.id}"
        ].each do |path|
          get path

          expect(response).to redirect_to("/#{workspace.slug}/"), "#{path} answered #{response.status}"
          expect(flash[:alert]).to eq("You are not a current member of this workspace")
        end
      end

      it "refuses every write" do
        expect(rename_feature).to eq("Original title")

        expect {
          post "#{base}/#{project.id}/features", params: { feature: { title: "Intruder" } }
          post "#{base}/#{project.id}/features/#{feature.id}/scenarios", params: { scenario: { title: "Intruder" } }
          delete "#{base}/#{project.id}/features/#{feature.id}/scenarios/#{scenario.id}"
          delete "#{base}/#{project.id}/features/#{feature.id}"
          delete "#{base}/#{project.id}"
        }.not_to change { [ Project.count, Feature.count, Scenario.count ] }
      end
    end
  end

  it "gives access back after rejoining" do
    member.leave!
    member.rejoin!

    get "#{base}/#{project.id}/features"

    expect(response).to have_http_status(:ok)
  end

  it "explains the refusal in the workspace the user lands on" do
    other_member = create(:workspace_member, user: user)
    member.leave!

    get base
    2.times { follow_redirect! }

    expect(request.fullpath).to eq("/#{other_member.workspace.slug}/projects")
    expect(response.body).to include("You are not a current member of this workspace")
  end

  it "sends a user without any other workspace to their pending invitations, without looping" do
    member.update!(status: "invited")

    get base
    follow_redirect!

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Pending invitations")
  end
end
