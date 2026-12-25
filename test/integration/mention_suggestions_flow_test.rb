# frozen_string_literal: true

require "test_helper"

class MessageBoardMentionSuggestionsFlowTest < ActionDispatch::IntegrationTest
  setup do
    @alice = create_host_user(username: "suggest-alice", name: "Suggest Alice")
    @bob = create_host_user(username: "suggest-bob", name: "Suggest Bob")
    @carol = create_host_user(username: "suggest-carol", name: "Suggest Carol")
    @dave = create_host_user(username: "suggest-dave", name: "Suggest Dave")
    @workspace = default_workspace
  end

  test "channel members and directory users are suggested for an @ query" do
    channel = create_channel(workspace: @workspace, name: "suggest-room", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @alice

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "suggest-bob" }
    assert_response :success
    assert_equal "application/json", response.media_type
    suggestions = response.parsed_body.fetch("suggestions")

    assert_equal [
      {
        "id" => @bob.id.to_s,
        "handle" => "suggest-bob",
        "name" => "Suggest Bob",
        "kind" => "user"
      }
    ], suggestions
    assert_no_match "password", response.body

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "@suggest-dave" }
    assert_response :success
    assert_equal "suggest-dave", response.parsed_body.fetch("suggestions").first.fetch("handle")
  end

  test "blank and channel queries include the @channel option and exclude the author" do
    channel = create_channel(workspace: @workspace, name: "suggest-channel", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @alice

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "" }
    assert_response :success
    suggestions = response.parsed_body.fetch("suggestions")

    assert_equal "channel", suggestions.first.fetch("handle")
    assert_equal "channel", suggestions.first.fetch("kind")
    handles = suggestions.map { |suggestion| suggestion.fetch("handle") }
    assert_includes handles, "suggest-bob"
    assert_not_includes handles, "suggest-alice"

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "chan" }
    assert_response :success
    assert_equal ["channel"], response.parsed_body.fetch("suggestions").map { |item| item.fetch("handle") }
  end

  test "channel member suggestions work without a configured directory" do
    channel = create_channel(workspace: @workspace, name: "suggest-no-directory", creator: @alice)
    add_member(channel, @bob)
    sign_in_as @alice
    previous_directory = MessageBoard.config.user_directory
    MessageBoard.config.user_directory = nil

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "bob" }
    assert_response :success
    assert_equal ["suggest-bob"], response.parsed_body.fetch("suggestions").map { |item| item.fetch("handle") }
  ensure
    MessageBoard.config.user_directory = previous_directory
  end

  test "unknown queries return no user suggestions" do
    channel = create_channel(workspace: @workspace, name: "suggest-empty", creator: @alice)
    sign_in_as @alice

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "nobody-here" }
    assert_response :success
    assert_empty response.parsed_body.fetch("suggestions")
  end

  test "private archived and cross-workspace channels are protected" do
    private_channel = create_channel(workspace: @workspace, name: "suggest-private", kind: "private", creator: @alice)
    archived_channel = create_channel(workspace: @workspace, name: "suggest-archived", creator: @alice)
    archived_channel.update!(archived_at: Time.current)

    sign_in_as @bob
    get chat_paths.channel_mention_suggestions_path(private_channel), params: { q: "suggest" }
    assert_response :not_found

    sign_in_as @alice
    get chat_paths.channel_mention_suggestions_path(private_channel), params: { q: "suggest" }
    assert_response :success
    get chat_paths.channel_mention_suggestions_path(archived_channel), params: { q: "suggest" }
    assert_response :not_found

    with_workspace_key("another-suggest-workspace") do
      get chat_paths.channel_mention_suggestions_path(private_channel), params: { q: "suggest" }
      assert_response :not_found
    end
  end

  test "signed out users are redirected to the host login page" do
    channel = create_channel(workspace: @workspace, name: "suggest-login", creator: @alice)

    get chat_paths.channel_mention_suggestions_path(channel), params: { q: "suggest" }
    assert_redirected_to host_paths.login_path
  end

  test "the channel composer wires up mention suggestions through Stimulus and the importmap" do
    channel = create_channel(workspace: @workspace, name: "suggest-composer", creator: @alice)
    channel.messages.create!(user_id: @alice.id.to_s, body: "Hi @suggest-bob")
    sign_in_as @alice

    get chat_paths.channel_path(channel)
    assert_response :success
    assert_select "form.mb-composer[data-controller='message-board--composer'][data-mb-mention-url=?]",
                  chat_paths.channel_mention_suggestions_path(channel)
    assert_select "form.mb-composer[data-action*='message-board--composer#handleInput']" \
                  "[data-action*='message-board--composer#handleKeydown']" \
                  "[data-action*='message-board--composer#handleWindowClick']"
    assert_select "textarea[data-composer='input'][data-message-board--composer-target='input']" \
                  "[aria-autocomplete='list'][aria-controls='mb-composer-mentions']"
    assert_select "#mb-composer-mentions[data-mb-mention-menu][data-message-board--composer-target='menu']" \
                  "[data-action*='message-board--composer#handleMenuClick'][role='listbox'][hidden]"
    assert_select "article#message-#{channel.messages.last.id}[data-controller='message-board--mention']" \
                  "[data-mb-message][data-mb-mentioned-user-ids=?]", @bob.id.to_s
    assert_select "script[type='importmap']" do |elements|
      assert_includes elements.first.text, '"message_board/application"'
    end
    assert_select "script[type='module']", text: /import "application"/
  end

  private

  def chat_paths
    MessageBoard::Engine.routes.url_helpers
  end
end
