# frozen_string_literal: true

require "rails_helper"

RSpec.describe WorkspaceMember, type: :model do
  describe "#api_token_valid?" do
    it "accepts the unexpired token of a current member" do
      expect(create(:workspace_member, :with_api_token)).to be_api_token_valid
    end

    it "rejects an expired token" do
      expect(create(:workspace_member, :with_expired_api_token)).not_to be_api_token_valid
    end

    # Covers tokens that survived a departure before #leave! revoked them.
    %w[left_workspace invited].each do |status|
      it "rejects an unexpired token when the status is #{status}" do
        member = create(:workspace_member, :with_api_token)
        member.update!(status: status)

        expect(member).not_to be_api_token_valid
      end
    end
  end

  describe "#leave!" do
    it "revokes the API token" do
      member = create(:workspace_member, :with_api_token)

      expect(member.leave!).to be(true)
      expect(member.reload).to have_attributes(status: "left_workspace", api_token: nil, api_token_expires_at: nil)
    end

    it "does not bring the token back when the member rejoins" do
      member = create(:workspace_member, :with_api_token)
      member.leave!
      member.rejoin!

      expect(member).not_to be_api_token_valid
    end
  end
end
