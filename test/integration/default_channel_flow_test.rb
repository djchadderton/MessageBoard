# frozen_string_literal: true

require "test_helper"

class MessageBoardDefaultChannelFlowTest < ActionDispatch::IntegrationTest
  setup do
    @alice = create_host_user(username: "default-alice", name: "Default Alice")
    @bob = create_host_user(username: "default-bob", name: "Default Bob")
    @workspace = default_workspace
  end

  test "signed-in users are subscribed to general by default only once" do
    general = @workspace.default_channel
    sign_in_as @alice

    assert_difference -> { general.memberships.count } => 1 do
      get host_paths.message_board_path
    end
    assert_response :success
    assert_select ".mb-sidebar .mb-channel-link", /general/
    assert_select ".mb-section[aria-labelledby='your-channels-heading'] .mb-card__title", "general"
    assert general.member?(@alice.id)

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      get host_paths.message_board_path
    end
  end

  test "users can read and post in general as default members" do
    general = @workspace.default_channel
    sign_in_as @alice

    get chat_paths.channel_path(general)
    assert_response :success
    assert_select "h1.mb-channel-title", /general/
    assert_select "form.mb-composer"
    assert_select "form[action=?] button", chat_paths.channel_membership_path(general), text: "Leave channel"

    assert_difference -> { general.messages.count } => 1 do
      post chat_paths.channel_messages_path(general), params: { message: { body: "Welcome to general" } }
    end
    assert_response :see_other

    delete host_paths.logout_path
    sign_in_as @bob
    get chat_paths.channel_path(general)

    assert_response :success
    assert_select ".mb-message__body", /Welcome to general/
    assert general.member?(@bob.id)
  end

  test "leaving general hides it and rejoining restores the membership" do
    general = @workspace.default_channel
    sign_in_as @bob
    get host_paths.message_board_path
    assert general.member?(@bob.id)

    delete chat_paths.channel_membership_path(general)

    assert_redirected_to chat_paths.channels_path
    assert_not general.member?(@bob.id)
    assert general.memberships.find_by(user_id: @bob.id).hidden_at.present?

    get host_paths.message_board_path
    assert_response :success
    assert_select ".mb-sidebar .mb-channel-link", count: 0
    assert_select ".mb-sidebar__empty"
    assert_select ".mb-section[aria-labelledby='discover-heading'] .mb-card__title", "general"
    assert_select "form[action=?] button", chat_paths.channel_membership_path(general), text: "Join"
    assert_not general.member?(@bob.id)

    post chat_paths.channel_membership_path(general)

    assert_redirected_to chat_paths.channel_path(general)
    assert general.member?(@bob.id)
    assert_nil general.memberships.find_by(user_id: @bob.id).hidden_at

    follow_redirect!
    assert_response :success
    assert_select "form[action=?] button", chat_paths.channel_membership_path(general), text: "Leave channel"
  end

  test "default-channel messages count as unread and appear through the host unread API" do
    general = @workspace.default_channel
    general.messages.create!(user_id: @alice.id.to_s, body: "General announcement")

    assert_equal({ unread: 1, tagged: 0 }, MessageBoard.unread_counts_for(@bob))
    assert general.member?(@bob.id)
    assert_equal 1, general.membership_for(@bob.id).unread_count
  end

  test "an existing workspace without general gets one created on access" do
    workspace = MessageBoard::Workspace.for_host_key!("legacy-default-workspace", name: "Legacy")
    workspace.channels.where(name: "general").delete_all
    assert_nil workspace.default_channel

    sign_in_as @alice
    with_workspace_key("legacy-default-workspace") do
      get host_paths.message_board_path
    end

    assert_response :success
    general = workspace.reload.default_channel
    assert_not_nil general
    assert_predicate general, :public_channel?
    assert general.member?(@alice.id)
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end
end
