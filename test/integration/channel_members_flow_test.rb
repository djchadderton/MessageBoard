# frozen_string_literal: true

require "test_helper"

class MessageBoardChannelMembersFlowTest < ActionDispatch::IntegrationTest
  setup do
    @alice = create_host_user(username: "members-flow-alice", name: "Members Flow Alice")
    @bob = create_host_user(username: "members-flow-bob", name: "Members Flow Bob")
    @carol = create_host_user(username: "members-flow-carol", name: "Members Flow Carol", admin: true)
    @dave = create_host_user(username: "members-flow-dave", name: "Members Flow Dave")
    @workspace = default_workspace
  end

  test "a channel member can open the member list from the channel header" do
    channel = create_channel(workspace: @workspace, name: "member-list", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @alice

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select "a[href=?]", chat_paths.channel_members_path(channel), text: "Members"

    get chat_paths.channel_members_path(channel)
    assert_response :success
    assert_select "h1", "Channel members"
    assert_select ".mb-member-row", count: 2
    assert_select ".mb-member-row__name", /Members Flow Alice.*\(you\)/m
    assert_select ".mb-member-row__name", /Members Flow Bob/
    assert_select ".mb-member-row__handle", "@members-flow-bob"
    assert_select ".mb-role-pill", count: 0
    assert_select ".mb-member-row__actions", count: 0
    assert_select "form.mb-member-search", count: 0
  end

  test "a global admin can search the directory and add a member without joining the channel" do
    channel = create_channel(workspace: @workspace, name: "add-room", creator: @alice)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Before Dave joined")
    sign_in_as @carol

    get chat_paths.channel_members_path(channel)
    assert_response :success
    assert_select "form.mb-member-search"
    assert_select ".mb-member-row", count: 1
    assert_select ".mb-member-row__actions button", "Remove"

    get chat_paths.channel_members_path(channel), params: { q: "members-flow-dave" }
    assert_response :success
    assert_select ".mb-member-results__heading", /members-flow-dave/
    assert_select ".mb-member-list--results .mb-member-row", count: 1
    assert_select ".mb-member-list--results .mb-member-row__name", "Members Flow Dave"
    assert_select ".mb-member-list--results .mb-member-row__handle", "@members-flow-dave"
    assert_select "button", "Add"

    assert_difference -> { channel.memberships.count } => 1 do
      post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
    end

    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    membership = channel.membership_for(@dave.id)
    assert_not membership.respond_to?(:role)
    assert_equal channel.messages.maximum(:id), membership.last_read_message_id
    assert_equal 0, membership.unread_count

    follow_redirect!
    assert_response :success
    assert_select ".mb-flash--notice", /Members Flow Dave was added to #add-room/
    assert_select ".mb-member-row", count: 2
    assert_select ".mb-member-row__name", /Members Flow Dave/

    delete host_paths.logout_path
    sign_in_as @dave
    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-sidebar .mb-channel-link", /add-room/

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-message__body", /Before Dave joined/
  end

  test "a signed-in non-member can view a public channel's member list but cannot manage it" do
    channel = create_channel(workspace: @workspace, name: "public-member-list", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @dave

    get chat_paths.channel_members_path(channel)
    assert_response :success
    assert_select "h1", "Channel members"
    assert_select ".mb-member-row", count: 2
    assert_select "form.mb-member-search", count: 0
    assert_select ".mb-member-row__actions", count: 0

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
    end
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /Only admins can manage channel members/
  end

  test "adding an existing member or an unknown user leaves memberships unchanged" do
    channel = create_channel(workspace: @workspace, name: "add-guards", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @carol
    get host_paths.message_board_path
    assert_response :success

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: @bob.id }
    end
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    follow_redirect!
    assert_select ".mb-flash--notice", /Members Flow Bob is already a member of #add-guards/

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: 999_999 }
    end
    assert_response :see_other
    follow_redirect!
    assert_select ".mb-flash--alert", /Could not find that user/

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: " " }
    end
    assert_response :see_other
    follow_redirect!
    assert_select ".mb-flash--alert", /Could not find that user/
  end

  test "adding members requires the configured host user directory" do
    channel = create_channel(workspace: @workspace, name: "directory-required", creator: @alice)
    sign_in_as @carol
    previous_directory = MessageBoard.config.user_directory
    MessageBoard.config.user_directory = nil

    get chat_paths.channel_members_path(channel)
    assert_response :success
    assert_select "form.mb-member-search", count: 0
    assert_select ".mb-notice", /MessageBoard.config.user_directory/

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: @bob.id }
    end
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /MessageBoard.config.user_directory/
  ensure
    MessageBoard.config.user_directory = previous_directory
  end

  test "a global admin can manage a private channel's members without reading its messages" do
    channel = create_channel(workspace: @workspace, name: "private-management", kind: "private", creator: @alice)
    add_member(channel, @bob)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Private roadmap")
    sign_in_as @carol

    get chat_paths.channel_path(channel)
    assert_response :not_found
    post chat_paths.channel_messages_path(channel), params: { message: { body: "Admin override" } }
    assert_response :not_found
    assert_not_includes MessageBoard::Message.pluck(:body), "Admin override"

    get chat_paths.channel_members_path(channel)
    assert_response :success
    assert_select ".mb-member-row", count: 2
    assert_select ".mb-member-row__name", /Members Flow Alice/
    assert_select ".mb-member-row__name", /Members Flow Bob/
    assert_select "form.mb-member-search"

    assert_difference -> { channel.memberships.count } => 1 do
      post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
    end
    assert_response :see_other
    assert channel.member?(@dave.id)
  end

  test "a global admin can remove a member and the removed user loses access" do
    channel = create_channel(workspace: @workspace, name: "remove-member", kind: "private", creator: @alice)
    bob_membership = add_member(channel, @bob)
    channel.messages.create!(user_id: @bob.id.to_s, body: "Bob's history stays")
    sign_in_as @carol

    assert_difference -> { channel.memberships.count } => -1 do
      delete chat_paths.channel_member_path(channel, bob_membership)
    end
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    assert_not channel.member?(@bob.id)
    assert_equal 1, channel.messages.count

    follow_redirect!
    assert_select ".mb-flash--notice", /Members Flow Bob was removed from #remove-member/
    assert_select ".mb-member-row", count: 1
    assert_select ".mb-member-row__name", count: 1, text: /Members Flow Alice/

    delete host_paths.logout_path
    sign_in_as @bob
    get chat_paths.channel_path(channel)
    assert_response :not_found
    get host_paths.message_board_path
    assert_no_match "remove-member", response.body
  end

  test "a global admin can remove themselves through member management" do
    channel = create_channel(workspace: @workspace, name: "self-remove", creator: @alice)
    carol_membership = add_member(channel, @carol)
    sign_in_as @carol

    get chat_paths.channel_members_path(channel)
    assert_select ".mb-member-row__actions button", "Leave channel"

    delete chat_paths.channel_member_path(channel, carol_membership)

    assert_response :see_other
    assert_redirected_to chat_paths.channels_path
    assert_not channel.member?(@carol.id)
    assert channel.member?(@alice.id)
    follow_redirect!
    assert_select ".mb-flash--notice", /You left #self-remove/
  end

  test "regular channel members cannot add or remove members" do
    channel = create_channel(workspace: @workspace, name: "member-permissions", kind: "private", creator: @alice)
    bob_membership = add_member(channel, @bob)
    sign_in_as @alice

    get chat_paths.channel_members_path(channel)
    assert_response :success
    assert_select ".mb-member-row", count: 2
    assert_select "form.mb-member-search", count: 0
    assert_select ".mb-member-row__actions", count: 0

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
    end
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /Only admins can manage channel members/

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      delete chat_paths.channel_member_path(channel, bob_membership)
    end
    assert_response :see_other
    assert channel.member?(@bob.id)
    follow_redirect!
    assert_select ".mb-flash--alert", /Only admins can manage channel members/
  end

  test "non-members cannot view or manage a private channel's members" do
    private_channel = create_channel(workspace: @workspace, name: "private-nonmember", kind: "private", creator: @alice)
    alice_membership = private_channel.membership_for(@alice.id)
    sign_in_as @bob

    get chat_paths.channel_members_path(private_channel)
    assert_response :not_found

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(private_channel), params: { user_id: @dave.id }
    end
    assert_response :not_found

    delete chat_paths.channel_member_path(private_channel, alice_membership)
    assert_response :not_found
    assert private_channel.member?(@alice.id)
  end

  test "channel member management is isolated by workspace" do
    channel = create_channel(workspace: @workspace, name: "members-isolated", creator: @alice)
    bob_membership = add_member(channel, @bob)
    sign_in_as @carol

    get chat_paths.channel_members_path(channel)
    assert_response :success

    with_workspace_key("another-workspace") do
      get chat_paths.channel_members_path(channel)
      assert_response :not_found

      assert_no_difference -> { MessageBoard::ChannelMembership.count } do
        post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
      end
      assert_response :not_found

      delete chat_paths.channel_member_path(channel, bob_membership)
      assert_response :not_found
    end

    assert channel.member?(@bob.id)
    assert_not channel.member?(@dave.id)
  end

  test "a deleted host user still appears in the member list as a former member" do
    channel = create_channel(workspace: @workspace, name: "deleted-member", creator: @alice)
    add_member(channel, @bob)
    @bob.destroy!
    sign_in_as @carol

    get chat_paths.channel_members_path(channel)

    assert_response :success
    assert_select ".mb-member-row__name", /Former member/
  end

  test "a member id from another channel cannot be removed through a different channel" do
    channel = create_channel(workspace: @workspace, name: "target-channel", creator: @alice)
    other_channel = create_channel(workspace: @workspace, name: "other-channel", creator: @alice)
    add_member(other_channel, @bob)
    other_membership = other_channel.membership_for(@bob.id)
    sign_in_as @carol

    delete chat_paths.channel_member_path(channel, other_membership)
    assert_response :not_found
    assert other_channel.member?(@bob.id)
  end

  test "signed out users cannot reach channel member endpoints" do
    channel = create_channel(workspace: @workspace, name: "members-after-logout", creator: @alice)
    bob_membership = add_member(channel, @bob)

    get chat_paths.channel_members_path(channel)
    assert_redirected_to host_paths.login_path

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
      assert_redirected_to host_paths.login_path
    end

    delete chat_paths.channel_member_path(channel, bob_membership)
    assert_redirected_to host_paths.login_path
    assert channel.member?(@bob.id)
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end
end
