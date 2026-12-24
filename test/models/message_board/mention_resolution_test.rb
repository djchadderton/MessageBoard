# frozen_string_literal: true

require "test_helper"

class MessageBoardMentionResolutionTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @alice = create_host_user(username: "mention-alice", name: "Mention Alice")
    @bob = create_host_user(username: "mention-bob", name: "Mention Bob")
    @carol = create_host_user(username: "mention-carol", name: "Mention Carol")
    @dave = create_host_user(username: "mention-dave", name: "Mention Dave")
    @channel = create_channel(workspace: @workspace, name: "mention-parsing", creator: @alice)
    add_member(@channel, @bob)
    add_member(@channel, @carol)
  end

  test "direct mentions create one mention row per mentioned user" do
    message = @channel.messages.create!(
      user_id: @alice.id.to_s,
      body: "Hi @mention-bob and @mention-carol, mail mention-dave@example.com"
    )

    assert_equal [@bob.id.to_s, @carol.id.to_s].sort, message.mentions.pluck(:user_id).sort
    assert message.mentions_user?(@bob.id)
    assert_not message.mentions_user?(@dave.id)
  end

  test "unknown and self mentions are ignored and duplicates collapse" do
    message = @channel.messages.create!(
      user_id: @alice.id.to_s,
      body: "@mention-alice @nobody @mention-bob @MENTION-BOB"
    )

    assert_equal [@bob.id.to_s], message.mentions.pluck(:user_id)
  end

  test "punctuation and handles with dots dashes and underscores are handled" do
    dotted = create_host_user(username: "mention.dot", name: "Dotted User")
    underscored = create_host_user(username: "mention_user", name: "Underscored User")
    add_member(@channel, dotted)
    add_member(@channel, underscored)

    message = @channel.messages.create!(
      user_id: @alice.id.to_s,
      body: "(@mention-bob.) @mention.dot! @mention_user? @mention-carol,"
    )

    assert_equal [@bob.id.to_s, dotted.id.to_s, underscored.id.to_s, @carol.id.to_s].sort,
                 message.mentions.pluck(:user_id).sort
  end

  test "@channel tags every current channel member except the author" do
    message = @channel.messages.create!(user_id: @alice.id.to_s, body: "@channel please review")

    assert_equal [@bob.id.to_s, @carol.id.to_s].sort, message.mentions.pluck(:user_id).sort
    assert_not message.mentions_user?(@alice.id)
    assert_not message.mentions_user?(@dave.id)
  end

  test "@channel matching is case insensitive and hidden memberships are skipped" do
    hidden_member = create_host_user(username: "mention-hidden", name: "Hidden Mention")
    @channel.memberships.create!(user_id: hidden_member.id.to_s, hidden_at: Time.current)

    message = @channel.messages.create!(user_id: @alice.id.to_s, body: "@CHANNEL update")

    assert_equal [@bob.id.to_s, @carol.id.to_s].sort, message.mentions.pluck(:user_id).sort
  end

  test "mentions outside the channel are resolved through the host directory" do
    message = @channel.messages.create!(user_id: @alice.id.to_s, body: "@mention-dave can you help?")

    assert_equal [@dave.id.to_s], message.mentions.pluck(:user_id)
  end

  test "member mentions and @channel work without a configured user directory" do
    previous_directory = MessageBoard.config.user_directory
    MessageBoard.config.user_directory = nil

    message = @channel.messages.create!(
      user_id: @alice.id.to_s,
      body: "@mention-bob @mention-dave @channel"
    )

    assert_equal [@bob.id.to_s, @carol.id.to_s].sort, message.mentions.pluck(:user_id).sort
  ensure
    MessageBoard.config.user_directory = previous_directory
  end

  test "updating a message body replaces its mentions" do
    message = @channel.messages.create!(user_id: @alice.id.to_s, body: "@mention-bob hi")
    assert_equal [@bob.id.to_s], message.mentions.pluck(:user_id)

    message.update!(body: "@mention-carol hi")

    assert_equal [@carol.id.to_s], message.mentions.pluck(:user_id)
  end
end
