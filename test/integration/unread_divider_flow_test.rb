# frozen_string_literal: true

require "test_helper"

class MessageBoardUnreadDividerFlowTest < ActionDispatch::IntegrationTest
  setup do
    @alice = create_host_user(username: "divider-alice", name: "Divider Alice")
    @bob = create_host_user(username: "divider-bob", name: "Divider Bob")
    @workspace = default_workspace
  end

  test "unread messages render a divider at the first unread message and stay unread until read" do
    channel = create_channel(workspace: @workspace, name: "divider-room", creator: @alice)
    read_message = channel.messages.create!(user_id: @alice.id.to_s, body: "Already read")
    membership = add_member(channel, @bob, last_read_message_id: read_message.id)
    own_message = channel.messages.create!(user_id: @bob.id.to_s, body: "My own reply")
    unread_message = channel.messages.create!(user_id: @alice.id.to_s, body: "New question")

    sign_in_as @bob
    get chat_paths.channel_path(channel)

    assert_response :success
    assert_select ".mb-timeline[data-controller='message-board--timeline']" \
                  "[data-message-board--timeline-read-url-value=?]" \
                  "[data-message-board--timeline-has-unread-value='true']" \
                  "[data-action='scroll->message-board--timeline#handleScroll']",
                  chat_paths.read_channel_membership_path(channel)
    assert_select "#mb-unread-divider.mb-unread-divider[role='separator'][aria-label='Unread messages']",
                  text: /Unread messages/
    assert_select "article#message-#{own_message.id} + #mb-unread-divider"
    assert_select "#mb-unread-divider + article#message-#{unread_message.id}"
    assert_select ".mb-sidebar .mb-channel-link.is-active.has-unread .mb-badge", "1"
    assert_equal read_message.id, membership.reload.last_read_message_id

    post chat_paths.read_channel_membership_path(channel),
         headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_select "turbo-stream[action='replace'][target='mb-sidebar']"
    sidebar = sidebar_fragment(response.body)
    assert_not_nil sidebar
    assert_empty sidebar.css(".mb-sidebar__summary")
    assert_empty sidebar.css(".mb-channel-link.has-unread")
    assert_equal unread_message.id, membership.reload.last_read_message_id

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select ".mb-timeline[data-message-board--timeline-has-unread-value='false']"
    assert_select "#mb-unread-divider", count: 0
    assert_select ".mb-sidebar .mb-badge", count: 0
  end

  test "marking a channel read refreshes sidebar totals for other unread channels" do
    channel_one = create_channel(workspace: @workspace, name: "divider-one", creator: @alice)
    channel_two = create_channel(workspace: @workspace, name: "divider-two", creator: @alice)
    add_member(channel_one, @bob)
    add_member(channel_two, @bob)
    channel_one.messages.create!(user_id: @alice.id.to_s, body: "Hey @divider-bob")
    channel_two.messages.create!(user_id: @alice.id.to_s, body: "Other unread")

    sign_in_as @bob
    post chat_paths.read_channel_membership_path(channel_one),
         headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    sidebar = sidebar_fragment(response.body)
    assert_not_nil sidebar
    assert_select sidebar, ".mb-sidebar__summary-item--unread .mb-sidebar__summary-count", "1"
    assert_select sidebar, ".mb-sidebar__summary-item--tagged .mb-sidebar__summary-count", "@0"
    assert_select sidebar, ".mb-channel-link.is-active .mb-badge", count: 0
    assert_select sidebar, ".mb-channel-link.has-unread .mb-channel-link__name", "divider-two"
    assert_equal 0, channel_one.membership_for(@bob.id).reload.unread_count
    assert_equal 1, channel_two.membership_for(@bob.id).reload.unread_count
  end

  test "read endpoint does not create memberships and enforces channel visibility" do
    public_channel = create_channel(workspace: @workspace, name: "divider-public", creator: @alice)
    private_channel = create_channel(workspace: @workspace, name: "divider-private", kind: "private", creator: @alice)
    archived_channel = create_channel(workspace: @workspace, name: "divider-archived", creator: @alice)
    archived_channel.update!(archived_at: Time.current)

    sign_in_as @bob
    get host_paths.message_board_path
    assert_response :success

    assert_no_difference -> { MessageBoard::ChannelMembership.count } do
      post chat_paths.read_channel_membership_path(public_channel),
           headers: { "Accept" => "text/vnd.turbo-stream.html" }
    end
    assert_response :no_content
    assert_not public_channel.member?(@bob.id)

    post chat_paths.read_channel_membership_path(private_channel),
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :not_found

    post chat_paths.read_channel_membership_path(archived_channel),
         headers: { "Accept" => "text/vnd.turbo-stream.html" }
    assert_response :not_found

    with_workspace_key("divider-other-workspace") do
      post chat_paths.read_channel_membership_path(public_channel),
           headers: { "Accept" => "text/vnd.turbo-stream.html" }
      assert_response :not_found
    end
  end

  test "signed out users cannot mark a channel read" do
    channel = create_channel(workspace: @workspace, name: "divider-signed-out", creator: @alice)
    add_member(channel, @bob)

    post chat_paths.read_channel_membership_path(channel),
         headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_redirected_to host_paths.login_path
    assert_nil channel.membership_for(@bob.id).last_read_message_id
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end

  def sidebar_fragment(body)
    html = body[/<turbo-stream[^>]*target="mb-sidebar"[^>]*>\s*<template>(.*)<\/template>\s*<\/turbo-stream>/m, 1]
    return nil if html.blank?

    Nokogiri::HTML.fragment(html)
  end
end
