# frozen_string_literal: true

module ProjectAccessible
  extend ActiveSupport::Concern

  private

  # Project membership outlives workspace membership, so both are required:
  # someone who left, was removed or has not accepted yet reaches no project.
  def accessible_projects
    return Project.none unless Current.workspace&.viewer?(current_user)

    Current.workspace.projects
      .joins(:project_members)
      .where(project_members: { email: current_user.email_address })
      .distinct
  end
end
