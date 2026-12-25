# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

class MessageBoardTurboStreamsFlowTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper

  setup do
    @alice = create_host_user(username: "stream-alice", name: "Stream Alice")
    @bob = create_host_user(username: "stream-bob", name: "Stream Bob")
    @workspace = default_workspace
  end

  test "the channel page subscribes to the authorized timeline stream" do
    channel = create_channel(workspace: @workspace, name: "stream-subscribe", creator: @alice)
    add_member(channel, @bob)

    sign_in_as @bob
    get chat_paths.channel_path(channel)

    assert_response :success
    assert_select "meta[name='action-cable-url'][content='/cable']"
    assert_select "main.mb-main[data-mb-current-user-id='#{@bob.id}']"
    assert_select "div#message-list.mb-message-list"
    assert_select "turbo-cable-stream-source[channel='MessageBoard::TimelineChannel'][data-channel-id='#{channel.id}']" do |elements|
      assert_equal 1, elements.size
      assert_equal message_board_signed_stream_name(channel), elements.first["signed-stream-name"]
    end
  end

  test "posting a message broadcasts a Turbo Stream for other channel viewers" do
    channel = create_channel(workspace: @workspace, name: "stream-broadcast", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @alice

    streams = nil
    assert_difference -> { channel.messages.count } => 1 do
      streams = capture_turbo_stream_broadcasts([channel, :timeline]) do
        post chat_paths.channel_messages_path(channel),
             params: { message: { body: "Hello @stream-bob <script>alert('x')</script> @channel" } }
      end
    end

    assert_response :see_other
    message = channel.messages.order(:id).last
    assert_redirected_to chat_paths.channel_path(channel, anchor: "message-#{message.id}")
    assert_equal %w[remove append], streams.map { |stream| stream["action"] }

    remove_stream, append_stream = streams
    assert_equal "message-list-empty", remove_stream["target"]
    assert_equal "message-list", append_stream["target"]

    article = append_stream.at_css("template article")
    assert_not_nil article
    assert_equal "message-#{message.id}", article["id"]
    assert_equal "Stream Alice", article.at_css(".mb-message__author").text
    assert_equal @bob.id.to_s, article["data-mb-mentioned-user-ids"].split(",").first
    assert_nil article.at_css(".mb-message--mention")
    assert_nil article.at_css(".mb-message__mention")
    assert_equal ["@stream-bob", "@channel"], article.css(".mb-mention").map { |node| node.text }
    assert_equal 0, article.css(".mb-message__body script").size
    assert_includes article.at_css(".mb-message__body").text, "<script>alert('x')</script>"
  end

  test "invalid messages and denied private-channel posts do not broadcast" do
    channel = create_channel(workspace: @workspace, name: "stream-invalid", creator: @alice)
    private_channel = create_channel(
      workspace: @workspace, name: "stream-private", kind: "private", creator: @alice
    )

    sign_in_as @alice
    assert_no_turbo_stream_broadcasts([channel, :timeline]) do
      post chat_paths.channel_messages_path(channel), params: { message: { body: "   " } }
    end
    assert_response :see_other

    sign_in_as @bob
    assert_no_turbo_stream_broadcasts([private_channel, :timeline]) do
      post chat_paths.channel_messages_path(private_channel), params: { message: { body: "Sneak in" } }
    end
    assert_response :not_found
  end

  test "messages sent through a public channel as a non-member still broadcast" do
    channel = create_channel(workspace: @workspace, name: "stream-public", creator: @alice)
    sign_in_as @bob

    streams = capture_turbo_stream_broadcasts([channel, :timeline]) do
      post chat_paths.channel_messages_path(channel), params: { message: { body: "Public hello" } }
    end

    assert_response :see_other
    assert_equal 1, streams.count { |stream| stream["action"] == "append" }
    assert_includes streams.map { |stream| stream.to_html }.join, "Public hello"
    assert_not channel.member?(@bob.id)
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end

  def message_board_signed_stream_name(channel)
    Turbo::StreamsChannel.signed_stream_name([channel, :timeline])
  end
end
