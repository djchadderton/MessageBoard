# frozen_string_literal: true

require "test_helper"

class MessageBoardChannelMembershipTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @alice = create_host_user(username: "membership-alice", name: "Membership Alice")
    @bob = create_host_user(username: "membership-bob", name: "Membership Bob")
    @channel = create_channel(workspace: @workspace, name: "membership-room", creator: @alice)
  end

  test "user ids are normalized to strings" do
    membership = @channel.memberships.create!(user_id: @bob.id)

    assert_equal @bob.id.to_s, membership.user_id
  end

  test "memberships do not store per-channel roles" do
    membership = add_member(@channel, @bob)

    assert_not MessageBoard::ChannelMembership.column_names.include?("role")
    assert_not membership.respond_to?(:role)
    assert_not membership.respond_to?(:admin?)
  end

  test "a user can only have one membership per channel" do
    duplicate = @channel.memberships.new(user_id: @alice.id.to_s)

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:user_id], "has already been taken"
  end

  test "unread_count excludes the user's own messages and tracks the read cursor" do
    membership = add_member(@channel, @bob, last_read_message_id: nil)

    first = @channel.messages.create!(user_id: @alice.id.to_s, body: "First")
    @channel.messages.create!(user_id: @bob.id.to_s, body: "Bob's own message")
    third = @channel.messages.create!(user_id: @alice.id.to_s, body: "Third")

    assert_equal 2, membership.unread_count

    assert membership.mark_read!(first.id)
    assert_equal 1, membership.unread_count

    assert membership.mark_read!(third.id)
    assert_equal 0, membership.unread_count

    assert_not membership.mark_read!(first.id), "the read cursor must not move backwards"
    assert_equal third.id, membership.reload.last_read_message_id
  end

  test "mark_read without an argument marks everything currently in the channel" do
    membership = add_member(@channel, @bob)
    @channel.messages.create!(user_id: @alice.id.to_s, body: "One")
    second = @channel.messages.create!(user_id: @alice.id.to_s, body: "Two")

    assert membership.mark_read!
    assert_equal second.id, membership.reload.last_read_message_id
    assert_equal 0, membership.unread_count
    assert_not membership.mark_read!

    @channel.messages.create!(user_id: @alice.id.to_s, body: "Three")
    assert_equal 1, membership.unread_count
  end

  test "unread_message? matches the unread query rules for a loaded message" do
    membership = add_member(@channel, @bob, last_read_message_id: nil)
    unrelated = @channel.messages.create!(user_id: @alice.id.to_s, body: "Other user's message")
    own = @channel.messages.create!(user_id: @bob.id.to_s, body: "Own message")
    deleted = @channel.messages.create!(user_id: @alice.id.to_s, body: "Deleted", deleted_at: Time.current)
    reply = @channel.messages.create!(user_id: @alice.id.to_s, body: "Reply", parent: unrelated)

    assert membership.unread_message?(unrelated)
    assert_not membership.unread_message?(own)
    assert_not membership.unread_message?(deleted)
    assert_not membership.unread_message?(reply)

    membership.mark_read!(unrelated.id)
    assert_not membership.reload.unread_message?(unrelated)
  end

  test "mark_read is a no-op for an empty channel without a cursor" do
    membership = add_member(@channel, @bob)

    assert_not membership.mark_read!
    assert_nil membership.reload.last_read_message_id
  end

  test "unread mention count tracks unread direct mentions after the read cursor" do
    membership = add_member(@channel, @bob)
    plain = @channel.messages.create!(user_id: @alice.id.to_s, body: "Plain update")
    tagged = @channel.messages.create!(user_id: @alice.id.to_s, body: "Hey @membership-bob")
    @channel.messages.create!(user_id: @bob.id.to_s, body: "Self note @membership-bob")

    assert_equal 2, membership.unread_count
    assert_equal 1, membership.unread_mention_count
    assert_equal 1, membership.unread_tagged_count
    assert_equal({ unread: 2, tagged: 1 }, membership.unread_counts)

    membership.mark_read!(plain.id)
    assert_equal 1, membership.unread_count
    assert_equal 1, membership.unread_mention_count

    membership.mark_read!(tagged.id)
    assert_equal 0, membership.unread_count
    assert_equal 0, membership.unread_mention_count
  end

  test "@channel mentions count for every member and deleted messages are excluded" do
    carol = create_host_user(username: "unread-carol", name: "Unread Carol")
    bob_membership = add_member(@channel, @bob)
    carol_membership = add_member(@channel, carol)

    @channel.messages.create!(user_id: @alice.id.to_s, body: "@channel release time")
    @channel.messages.create!(
      user_id: @alice.id.to_s,
      body: "@channel deleted update",
      deleted_at: Time.current
    )

    assert_equal 1, bob_membership.unread_mention_count
    assert_equal 1, carol_membership.unread_mention_count
    assert_equal 1, bob_membership.unread_count
  end

  test "hidden memberships are excluded from the visible scope" do
    visible_membership = add_member(@channel, @bob)
    hidden_member = create_host_user(username: "hidden-member", name: "Hidden")
    hidden_membership = @channel.memberships.create!(user_id: hidden_member.id.to_s, hidden_at: Time.current)

    visible = MessageBoard::ChannelMembership.visible.where(channel_id: @channel.id)
    assert_includes visible, visible_membership
    assert_not_includes visible, hidden_membership
    assert_equal @channel.memberships.count - 1, visible.count
  end
end
