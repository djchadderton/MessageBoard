# frozen_string_literal: true

require "test_helper"

class MessageBoardReactionAndMentionTest < ActiveSupport::TestCase
  setup do
    @workspace = default_workspace
    @alice = create_host_user(username: "reaction-alice", name: "Reaction Alice")
    @bob = create_host_user(username: "reaction-bob", name: "Reaction Bob")
    @channel = create_channel(workspace: @workspace, name: "reaction-room", creator: @alice)
    @message = @channel.messages.create!(user_id: @alice.id.to_s, body: "React to me")
  end

  test "reaction names are stripped and unique per user and message" do
    reaction = @message.reactions.create!(user_id: @alice.id, name: "  tada  ")
    duplicate = @message.reactions.new(user_id: @alice.id.to_s, name: "tada")

    assert_equal "tada", reaction.name
    assert_equal @alice.id.to_s, reaction.user_id
    assert_not duplicate.valid?
  end

  test "different users can add the same reaction" do
    @message.reactions.create!(user_id: @alice.id.to_s, name: "tada")
    other = @message.reactions.create!(user_id: @bob.id.to_s, name: "tada")

    assert_predicate other, :persisted?
  end

  test "mentions are unique per message and store string user IDs" do
    mention = @message.mentions.create!(user_id: @bob.id)
    duplicate = @message.mentions.new(user_id: @bob.id.to_s)

    assert_equal @bob.id.to_s, mention.user_id
    assert_not duplicate.valid?
  end

  test "deleting a message removes its reactions and mentions" do
    @message.reactions.create!(user_id: @alice.id.to_s, name: "tada")
    @message.mentions.create!(user_id: @bob.id.to_s)

    assert_difference -> { MessageBoard::Reaction.count } => -1,
                      -> { MessageBoard::Mention.count } => -1 do
      @message.destroy!
    end
  end
end
