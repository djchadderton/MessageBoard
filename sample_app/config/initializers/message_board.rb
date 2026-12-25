# frozen_string_literal: true

# The sample host configures MessageBoard against its own User model and
# session-based authentication. No chat tables are added to the users table and
# the User model does not know that MessageBoard exists.
MessageBoard.configure do |config|
  config.parent_controller = "ApplicationController"
  config.layout = "application"

  config.user_class_name = "User"
  config.current_user = ->(controller) { controller.send(:current_user) }

  # Real-time timeline subscriptions use the default cable_current_user,
  # which reads `current_user` from ApplicationCable::Connection.

  config.workspace_key = ->(_context) { "sample-workspace" }
  config.workspace_name = ->(_context) { "Sample Workspace" }

  config.display_name = ->(user) { user.name }
  config.mention_handle = ->(user) { user.username }
  # Global admins can manage channel membership for any channel in the
  # workspace. This is not a per-channel role.
  config.admin_check = ->(user) { user.admin? }

  # User pickers (invites, mentions, direct messages) only ever see users from
  # this host-defined directory.
  config.user_directory = ->(query, _current_user) do
    pattern = "%#{User.sanitize_sql_like(query.downcase)}%"
    User.where("username LIKE :query OR name LIKE :query", query: pattern).order(:username).limit(20)
  end
end
