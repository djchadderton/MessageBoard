# frozen_string_literal: true

require "test_helper"
require "action_cable/connection/test_case"

class ApplicationCableConnectionTest < ActionCable::Connection::TestCase
  tests ApplicationCable::Connection

  test "connects with the signed-in host session" do
    user = create_host_user(username: "cable-connection-user", name: "Cable Connection User")

    connect session: { user_id: user.id }

    assert_equal user, connection.current_user
  end

  test "rejects connections without a signed-in host session" do
    assert_reject_connection { connect }
  end
end
