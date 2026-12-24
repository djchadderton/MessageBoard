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

  test "a channel member can open the member list and see roles" do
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
    assert_select ".mb-member-row__role .mb-role-pill", "Admin"
    assert_select ".mb-member-row__role .mb-role-pill--member", "Member"
    assert_select "form.mb-member-search"
    assert_select "button", "Promote to admin"
    assert_select ".mb-member-row__actions", text: /Last admin/
  end

  test "an admin can search the host directory and add a member" do
    channel = create_channel(workspace: @workspace, name: "add-room", creator: @alice)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Before Dave joined")
    sign_in_as @alice

    get chat_paths.channel_members_path(channel), params: { q: "members-flow-dave" }
    assert_response :success
    assert_select ".mb-member-results__heading", /members-flow-dave/
    assert_select ".mb-member-list--results .mb-member-row", count: 1
    assert_select ".mb-member-list--results .mb-member-row__name", "Members Flow Dave"
    assert_select ".mb-member-row__handle", "@members-flow-dave"
    assert_select "button", "Add"

    assert_difference -> { channel.memberships.count } => 1 do
      post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
    end

    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    membership = channel.membership_for(@dave.id)
    assert_equal "member", membership.role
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

  test "adding an existing member or an unknown user leaves memberships unchanged" do
    channel = create_channel(workspace: @workspace, name: "add-guards", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @alice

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
    sign_in_as @alice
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

  test "an admin can promote a member and demote an admin" do
    channel = create_channel(workspace: @workspace, name: "role-changes", creator: @alice)
    bob_membership = add_member(channel, @bob)
    sign_in_as @alice

    patch chat_paths.channel_member_path(channel, bob_membership), params: { role: "admin" }
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    assert_predicate bob_membership.reload, :admin?

    follow_redirect!
    assert_select ".mb-flash--notice", /Members Flow Bob is now an admin of #role-changes/
    assert_select "#member-#{bob_membership.id} .mb-role-pill", "Admin"
    assert_select "#member-#{bob_membership.id} button", "Demote to member"

    patch chat_paths.channel_member_path(channel, bob_membership), params: { member: { role: "member" } }
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    assert_not bob_membership.reload.admin?
    assert_equal "member", bob_membership.role

    follow_redirect!
    assert_select ".mb-flash--notice", /Members Flow Bob is now a member of #role-changes/
    assert_select "#member-#{bob_membership.id} .mb-role-pill--member", "Member"
    assert_select "#member-#{bob_membership.id} button", "Promote to admin"
  end

  test "invalid roles are rejected without changing a membership" do
    channel = create_channel(workspace: @workspace, name: "invalid-role", creator: @alice)
    bob_membership = add_member(channel, @bob)
    sign_in_as @alice

    patch chat_paths.channel_member_path(channel, bob_membership), params: { role: "owner" }

    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    assert_equal "member", bob_membership.reload.role
    follow_redirect!
    assert_select ".mb-flash--alert", /Choose either member or admin/
  end

  test "the last admin cannot be demoted or removed" do
    channel = create_channel(workspace: @workspace, name: "keep-an-admin", creator: @alice)
    alice_membership = channel.membership_for(@alice.id)
    sign_in_as @alice

    patch chat_paths.channel_member_path(channel, alice_membership), params: { role: "member" }
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /Promote another admin before demoting the last admin of #keep-an-admin/
    assert_predicate alice_membership.reload, :admin?

    delete chat_paths.channel_member_path(channel, alice_membership)
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    follow_redirect!
    assert_select ".mb-flash--alert", /Promote another admin before removing the last admin of #keep-an-admin/
    assert channel.member?(@alice.id)
    assert channel.admin?(@alice.id)
  end

  test "an admin can demote themselves and another admin can remove them" do
    channel = create_channel(workspace: @workspace, name: "two-admins", creator: @alice)
    alice_membership = channel.membership_for(@alice.id)
    bob_membership = add_member(channel, @bob)
    sign_in_as @alice

    patch chat_paths.channel_member_path(channel, bob_membership), params: { role: "admin" }
    assert_response :see_other
    assert_predicate bob_membership.reload, :admin?

    patch chat_paths.channel_member_path(channel, alice_membership), params: { role: "member" }
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    assert_equal "member", alice_membership.reload.role
    assert_predicate bob_membership.reload, :admin?

    delete host_paths.logout_path
    sign_in_as @bob
    delete chat_paths.channel_member_path(channel, alice_membership)
    assert_response :see_other
    assert_redirected_to chat_paths.channel_members_path(channel)
    assert_not channel.member?(@alice.id)
    assert channel.admin?(@bob.id)
    assert_equal 1, channel.memberships.count
  end

  test "an admin can remove a member and the removed user loses access" do
    channel = create_channel(workspace: @workspace, name: "remove-member", kind: "private", creator: @alice)
    bob_membership = add_member(channel, @bob)
    channel.messages.create!(user_id: @bob.id.to_s, body: "Bob's history stays")
    sign_in_as @alice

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

  test "an admin who is not the last admin can remove themselves through member management" do
    channel = create_channel(workspace: @workspace, name: "self-remove", creator: @alice)
    alice_membership = channel.membership_for(@alice.id)
    add_member(channel, @bob, role: "admin")
    sign_in_as @alice

    delete chat_paths.channel_member_path(channel, alice_membership)

    assert_response :see_other
    assert_redirected_to chat_paths.channels_path
    assert_not channel.member?(@alice.id)
    assert channel.admin?(@bob.id)
    follow_redirect!
    assert_select ".mb-flash--notice", /You left #self-remove/
  end

  test "regular members can view the list but cannot manage members" do
    channel = create_channel(workspace: @workspace, name: "member-permissions", kind: "private", creator: @alice)
    bob_membership = add_member(channel, @bob)
    alice_membership = channel.membership_for(@alice.id)
    sign_in_as @bob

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
    assert_select ".mb-flash--alert", /Only channel admins can manage members/

    patch chat_paths.channel_member_path(channel, bob_membership), params: { role: "admin" }
    assert_response :see_other
    assert_not bob_membership.reload.admin?
    follow_redirect!
    assert_select ".mb-flash--alert", /Only channel admins can manage members/

    delete chat_paths.channel_member_path(channel, alice_membership)
    assert_response :see_other
    assert channel.member?(@alice.id)
    follow_redirect!
    assert_select ".mb-flash--alert", /Only channel admins can manage members/
  end

  test "a host admin flag never grants channel member management access" do
    private_channel = create_channel(workspace: @workspace, name: "host-admin-no-access", kind: "private", creator: @alice)
    bob_membership = add_member(private_channel, @bob)
    public_channel = create_channel(workspace: @workspace, name: "public-host-admin-no-access", creator: @alice)
    sign_in_as @carol

    get chat_paths.channel_members_path(private_channel)
    assert_response :not_found

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.channel_members_path(private_channel), params: { user_id: @dave.id }
    end
    assert_response :not_found

    patch chat_paths.channel_member_path(private_channel, bob_membership), params: { role: "admin" }
    assert_response :not_found
    assert_not private_channel.admin?(@bob.id)

    delete chat_paths.channel_member_path(private_channel, bob_membership)
    assert_response :not_found
    assert private_channel.member?(@bob.id)

    get chat_paths.channel_members_path(public_channel)
    assert_response :not_found
    post chat_paths.channel_members_path(public_channel), params: { user_id: @dave.id }
    assert_response :not_found
  end

  test "channel member management is isolated by workspace" do
    channel = create_channel(workspace: @workspace, name: "members-isolated", creator: @alice)
    bob_membership = add_member(channel, @bob)
    sign_in_as @alice

    get chat_paths.channel_members_path(channel)
    assert_response :success

    with_workspace_key("another-workspace") do
      get chat_paths.channel_members_path(channel)
      assert_response :not_found

      assert_no_difference -> { MessageBoard::ChannelMembership.count } do
        post chat_paths.channel_members_path(channel), params: { user_id: @dave.id }
      end
      assert_response :not_found

      patch chat_paths.channel_member_path(channel, bob_membership), params: { role: "admin" }
      assert_response :not_found

      delete chat_paths.channel_member_path(channel, bob_membership)
      assert_response :not_found
    end

    assert_not channel.admin?(@bob.id)
    assert channel.member?(@bob.id)
    assert_not channel.member?(@dave.id)
  end

  test "a deleted host user still appears in the member list as a former member" do
    channel = create_channel(workspace: @workspace, name: "deleted-member", creator: @alice)
    add_member(channel, @bob)
    @bob.destroy!
    sign_in_as @alice

    get chat_paths.channel_members_path(channel)

    assert_response :success
    assert_select ".mb-member-row__name", /Former member/
  end

  test "a member id from another channel cannot be changed through a different channel" do
    channel = create_channel(workspace: @workspace, name: "target-channel", creator: @alice)
    other_channel = create_channel(workspace: @workspace, name: "other-channel", creator: @alice)
    add_member(other_channel, @bob)
    other_membership = other_channel.membership_for(@bob.id)
    sign_in_as @alice

    patch chat_paths.channel_member_path(channel, other_membership), params: { role: "admin" }
    assert_response :not_found
    assert_not other_membership.reload.admin?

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

    patch chat_paths.channel_member_path(channel, bob_membership), params: { role: "admin" }
    assert_redirected_to host_paths.login_path
    assert_not bob_membership.reload.admin?

    delete chat_paths.channel_member_path(channel, bob_membership)
    assert_redirected_to host_paths.login_path
    assert channel.member?(@bob.id)
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end
end
