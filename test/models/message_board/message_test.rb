# frozen_string_literal: true

require "test_helper"

class MessageBoardMessageTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @alice = create_host_user(username: "message-alice", name: "Message Alice")
    @channel = create_channel(workspace: @workspace, name: "message-room", creator: @alice)
    @other_channel = create_channel(workspace: @workspace, name: "other-room", creator: @alice)
  end

  test "body whitespace is normalized" do
    message = @channel.messages.create!(user_id: @alice.id.to_s, body: "  Hello\r\nworld  ")

    assert_equal "Hello\nworld", message.body
  end

  test "body is required and limited to 4000 characters" do
    blank = @channel.messages.new(user_id: @alice.id.to_s, body: "   ")
    too_long = @channel.messages.new(user_id: @alice.id.to_s, body: "a" * 4001)
    longest = @channel.messages.new(user_id: @alice.id.to_s, body: "a" * 4000)

    assert_not blank.valid?
    assert_not too_long.valid?
    assert_includes too_long.errors[:body], "is too long (maximum is 4000 characters)"
    assert_predicate longest, :valid?
  end

  test "user_id is required" do
    message = @channel.messages.new(body: "No author")

    assert_not message.valid?
    assert_includes message.errors[:user_id], "can't be blank"
  end

  test "host user IDs are stored as strings" do
    message = @channel.messages.create!(user_id: @alice.id, body: "String author")

    assert_equal @alice.id.to_s, message.reload.user_id
    assert_instance_of String, message.user_id
    assert_equal [message], @channel.messages.where(user_id: @alice.id.to_s).to_a
  end

  test "a reply must belong to the same channel" do
    parent = @other_channel.messages.create!(user_id: @alice.id.to_s, body: "Parent")
    reply = @channel.messages.new(user_id: @alice.id.to_s, body: "Reply", parent: parent)

    assert_not reply.valid?
    assert_includes reply.errors[:parent], "must belong to the same channel"
  end

  test "replies can only be attached to top-level messages" do
    parent = @channel.messages.create!(user_id: @alice.id.to_s, body: "Parent")
    reply = @channel.messages.create!(user_id: @alice.id.to_s, body: "Reply", parent: parent)
    nested_reply = @channel.messages.new(user_id: @alice.id.to_s, body: "Nested", parent: reply)

    assert_not nested_reply.valid?
    assert_includes nested_reply.errors[:parent], "must be a top-level message"
  end

  test "a valid reply shares the channel and is not top-level" do
    parent = @channel.messages.create!(user_id: @alice.id.to_s, body: "Parent")
    reply = @channel.messages.create!(user_id: @alice.id.to_s, body: "Reply", parent: parent)

    assert_equal @channel.id, reply.channel_id
    assert_not reply.root?
    assert_not_includes MessageBoard::Message.top_level, reply
  end

  test "visible excludes soft-deleted messages" do
    kept = @channel.messages.create!(user_id: @alice.id.to_s, body: "Kept")
    removed = @channel.messages.create!(user_id: @alice.id.to_s, body: "Removed", deleted_at: Time.current)

    assert_equal [kept], MessageBoard::Message.visible.to_a
    assert_predicate removed, :deleted?
  end
end
