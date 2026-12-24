# frozen_string_literal: true

ENV["RAILS_ENV"] = "test"

require_relative "../sample_app/config/environment"

# The engine suite runs from the repository root while the test database and
# copied migrations belong to the sample host at sample_app/.
ActiveRecord::Migrator.migrations_paths = [Rails.root.join("db/migrate").to_s]

require "rails/test_help"

module MessageBoardTestHelpers
  DEFAULT_WORKSPACE_KEY = "sample-workspace"

  def default_workspace
    MessageBoard::Workspace.for_host_key!(DEFAULT_WORKSPACE_KEY, name: "Sample Workspace")
  end

  def create_host_user(username:, name:, admin: false, id: nil)
    attributes = { username: username, name: name, password: "password", admin: admin }
    attributes[:id] = id if id
    User.create!(attributes)
  end

  # Integration tests delegate route helpers to the current session, whose
  # cached url_options pick up the engine's script name after an engine request.
  # Build host paths from the application's route set directly so assertions are
  # independent of the last request's engine mount point.
  def host_paths
    Rails.application.routes.url_helpers
  end

  def sign_in_as(user, password: "password")
    post host_paths.login_path, params: { username: user.username, password: password }
  end

  def create_channel(workspace:, name:, creator:, kind: "public", topic: nil)
    channel = workspace.channels.create!(name: name, kind: kind, topic: topic, created_by_id: creator.id.to_s)
    channel.memberships.create!(user_id: creator.id.to_s, role: "admin")
    channel
  end

  def add_member(channel, user, role: "member", last_read_message_id: nil)
    channel.memberships.create!(user_id: user.id.to_s, role: role, last_read_message_id: last_read_message_id)
  end

  def with_message_board_config(new_config)
    previous = MessageBoard.instance_variable_get(:@config)
    MessageBoard.instance_variable_set(:@config, new_config)
    yield new_config
  ensure
    MessageBoard.instance_variable_set(:@config, previous)
  end

  def with_workspace_key(key)
    previous = MessageBoard.config.workspace_key
    MessageBoard.config.workspace_key = ->(_context) { key }
    yield
  ensure
    MessageBoard.config.workspace_key = previous
  end
end

module ActiveSupport
  class TestCase
    parallelize(workers: 1)

    include MessageBoardTestHelpers
  end
end
