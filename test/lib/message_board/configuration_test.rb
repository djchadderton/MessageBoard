# frozen_string_literal: true

require "test_helper"

class MessageBoardConfigurationTest < ActiveSupport::TestCase
  test "new configurations have safe, documented defaults" do
    config = MessageBoard::Configuration.new

    assert_equal ActionController::Base, config.parent_controller_class
    assert_equal "message_board/application", config.layout
    assert_equal "User", config.user_class_name
    assert_equal "default", config.workspace_key.call(Object.new)
    assert_equal "Team chat", config.workspace_name.call(Object.new)
    assert_nil config.user_directory
    assert_equal false, config.admin_check.call(Object.new)
    assert_nil config.avatar_url.call(Object.new)
  end

  test "a blank workspace key is rejected by the host boundary" do
    config = MessageBoard::Configuration.new
    config.workspace_key = ->(_context) { "  " }

    with_message_board_config(config) do
      error = assert_raises(MessageBoard::ConfigurationError) do
        MessageBoard::Host.workspace(Object.new)
      end
      assert_match "blank", error.message
    end
  end

  test "custom configuration is exposed through MessageBoard.configure" do
    config = MessageBoard::Configuration.new
    with_message_board_config(config) do
      MessageBoard.configure { |current| current.workspace_name = ->(_context) { "Custom" } }
      assert_equal "Custom", MessageBoard.config.workspace_name.call(nil)
    end
  end
end
