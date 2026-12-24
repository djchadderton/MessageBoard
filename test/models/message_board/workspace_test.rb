# frozen_string_literal: true

require "test_helper"

class MessageBoardWorkspaceTest < ActiveSupport::TestCase
  test "for_host_key creates and reuses a workspace" do
    workspace = MessageBoard::Workspace.for_host_key!("acme", name: "Acme Chat")

    assert_predicate workspace, :persisted?
    assert_equal "acme", workspace.host_key
    assert_equal "Acme Chat", workspace.name
    assert_equal workspace, MessageBoard::Workspace.for_host_key!(:"acme", name: "Ignored after creation")
  end

  test "for_host_key rejects a blank key" do
    assert_raises(ArgumentError) { MessageBoard::Workspace.for_host_key!("  ") }
  end

  test "host_key is unique" do
    MessageBoard::Workspace.create!(host_key: "unique-key", name: "First")
    duplicate = MessageBoard::Workspace.new(host_key: "unique-key", name: "Second")

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:host_key], "has already been taken"
  end

  test "name and host_key are required" do
    workspace = MessageBoard::Workspace.new(host_key: "", name: " ")

    assert_not workspace.valid?
    assert_includes workspace.errors[:host_key], "can't be blank"
    assert_includes workspace.errors[:name], "can't be blank"
  end
end
