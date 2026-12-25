# frozen_string_literal: true

require "test_helper"
require "action_cable/channel/test_case"

class MessageBoardTimelineChannelTest < ActionCable::Channel::TestCase
  tests MessageBoard::TimelineChannel

  setup do
    @alice = create_host_user(username: "timeline-channel-alice", name: "Timeline Channel Alice")
    @bob = create_host_user(username: "timeline-channel-bob", name: "Timeline Channel Bob")
    @workspace = default_workspace
    @public_channel = create_channel(workspace: @workspace, name: "timeline-channel-public", creator: @alice)
    @private_channel = create_channel(
      workspace: @workspace, name: "timeline-channel-private", kind: "private", creator: @alice
    )
  end

  test "a signed-in user can subscribe to an active public channel timeline" do
    stub_connection(current_user: @bob)

    subscribe_timeline(@public_channel)

    assert_predicate subscription, :confirmed?
    assert_has_stream timeline_stream_name(@public_channel)
  end

  test "a private channel requires membership for timeline updates" do
    stub_connection(current_user: @bob)

    subscribe_timeline(@private_channel)
    assert_predicate subscription, :rejected?
    assert_no_streams

    add_member(@private_channel, @bob)
    subscribe_timeline(@private_channel)
    assert_predicate subscription, :confirmed?
    assert_has_stream timeline_stream_name(@private_channel)
  end

  test "archived channels reject non-members but allow members" do
    archived = create_channel(workspace: @workspace, name: "timeline-channel-archived", creator: @alice)
    archived.update!(archived_at: Time.current)

    stub_connection(current_user: @bob)
    subscribe_timeline(archived)
    assert_predicate subscription, :rejected?

    add_member(archived, @bob)
    subscribe_timeline(archived)
    assert_predicate subscription, :confirmed?
    assert_has_stream timeline_stream_name(archived)
  end

  test "hidden memberships do not authorize private or archived timeline subscriptions" do
    stub_connection(current_user: @bob)

    add_member(@private_channel, @bob)
    @private_channel.membership_for(@bob.id).update!(hidden_at: Time.current)
    subscribe_timeline(@private_channel)
    assert_predicate subscription, :rejected?

    archived = create_channel(workspace: @workspace, name: "timeline-channel-hidden-archived", creator: @alice)
    archived.update!(archived_at: Time.current)
    add_member(archived, @bob)
    archived.membership_for(@bob.id).update!(hidden_at: Time.current)
    subscribe_timeline(archived)
    assert_predicate subscription, :rejected?
    assert_no_streams
  end

  test "subscriptions require a signed-in host user, matching signature, and same workspace" do
    signed_name = timeline_signed_stream_name(@public_channel)

    stub_connection(current_user: nil)
    subscribe_timeline(@public_channel, signed_stream_name: signed_name)
    assert_predicate subscription, :rejected?

    stub_connection(current_user: @bob)
    subscribe channel_id: @public_channel.id, signed_stream_name: "tampered"
    assert_predicate subscription, :rejected?

    other_channel = create_channel(workspace: @workspace, name: "timeline-channel-other", creator: @alice)
    subscribe channel_id: @public_channel.id,
              signed_stream_name: timeline_signed_stream_name(other_channel)
    assert_predicate subscription, :rejected?

    with_workspace_key("timeline-channel-other-workspace") do
      subscribe_timeline(@public_channel, signed_stream_name: signed_name)
      assert_predicate subscription, :rejected?
    end
  end

  private

  def subscribe_timeline(channel, signed_stream_name: timeline_signed_stream_name(channel))
    subscribe channel_id: channel.id, signed_stream_name: signed_stream_name
  end

  def timeline_signed_stream_name(channel)
    MessageBoard::TimelineChannel.signed_stream_name([channel, :timeline])
  end

  def timeline_stream_name(channel)
    Turbo::StreamsChannel.verified_stream_name(timeline_signed_stream_name(channel))
  end
end
