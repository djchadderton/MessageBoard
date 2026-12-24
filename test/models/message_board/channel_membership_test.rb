# frozen_string_literal: true

require "test_helper"

class MessageBoardChannelMembershipTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @alice = create_host_user(username: "membership-alice", name: "Membership Alice")
    @bob = create_host_user(username: "membership-bob", name: "Membership Bob")
    @channel = create_channel(workspace: @workspace, name: "membership-room", creator: @alice)
  end

  test "a new membership defaults to the member role" do
    membership = add_member(@channel, @bob)

    assert_equal "member", membership.role
    assert_not membership.admin?
  end

  test "a user can only have one membership per channel" do
    duplicate = @channel.memberships.new(user_id: @alice.id.to_s)

    assert_not duplicate.valid?
    assert_includes duplicate.errors[:user_id], "has already been taken"
  end

  test "roles are limited to member and admin" do
    membership = @channel.memberships.new(user_id: @bob.id.to_s, role: "owner")

    assert_not membership.valid?
    assert_includes membership.errors[:role], "is not included in the list"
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

  test "mark_read is a no-op for an empty channel without a cursor" do
    membership = add_member(@channel, @bob)

    assert_not membership.mark_read!
    assert_nil membership.reload.last_read_message_id
  end

  test "last_admin? is true only for the sole remaining admin" do
    alice_membership = @channel.membership_for(@alice.id)
    bob_membership = add_member(@channel, @bob)

    assert alice_membership.last_admin?
    assert_not bob_membership.last_admin?

    bob_membership.update!(role: "admin")
    assert_not alice_membership.reload.last_admin?
    assert_not bob_membership.reload.last_admin?

    alice_membership.destroy!
    assert bob_membership.reload.last_admin?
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
