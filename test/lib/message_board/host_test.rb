# frozen_string_literal: true

require "test_helper"

class MessageBoardHostTest < ActiveSupport::TestCase
  # Minimal host-like model with a UUID primary key, used to prove that the
  # adapter does not assume integer user IDs.
  class UuidHostRecord
    Record = Struct.new(:uuid, :name)

    class << self
      attr_accessor :records

      def primary_key
        "uuid"
      end

      def where(conditions)
        ids = Array(conditions.fetch(primary_key)).map(&:to_s)
        Array(records).select { |record| ids.include?(record.uuid) }
      end
    end
  end

  setup do
    @alice = create_host_user(username: "alice-host", name: "Alice Host")
    @bob = create_host_user(username: "bob-host", name: "Bob Host")
  end

  test "find_users returns a hash keyed by string host IDs" do
    users = MessageBoard::Host.find_users([@alice.id, @bob.id, 999_999])

    assert_equal [@alice.id.to_s, @bob.id.to_s].sort, users.keys.sort
    assert_equal "Alice Host", users.fetch(@alice.id.to_s).name
    assert_nil users[999_999.to_s]
  end

  test "find_users works with UUID-style host primary keys" do
    uuid = "9f0e4d4e-2f4e-4bb7-9d0c-b5e0a8ab6a11"
    UuidHostRecord.records = [UuidHostRecord::Record.new(uuid, "Uma UUID")]
    config = MessageBoard::Configuration.new
    config.user_class_name = "MessageBoardHostTest::UuidHostRecord"

    with_message_board_config(config) do
      users = MessageBoard::Host.find_users([uuid, "missing-id"])

      assert_equal [uuid], users.keys
      assert_equal "Uma UUID", users.fetch(uuid).name
    end
  ensure
    UuidHostRecord.records = []
  end

  test "current_user raises NotAuthenticated when the resolver returns nil" do
    config = MessageBoard::Configuration.new
    config.current_user = ->(_controller) { nil }

    with_message_board_config(config) do
      assert_raises(MessageBoard::NotAuthenticated) do
        MessageBoard::Host.current_user(Object.new)
      end
    end
  end

  test "current_user returns the host user from the resolver" do
    assert_equal @alice, MessageBoard::Host.current_user(Struct.new(:current_user).new(@alice))
  end

  test "the default display name and mention handle fall back to sensible values" do
    config = MessageBoard::Configuration.new
    user = Struct.new(:id, :full_name).new(42, "Ada Lovelace")

    with_message_board_config(config) do
      assert_equal "Ada Lovelace", MessageBoard::Host.display_name(user)
      assert_equal "user-42", MessageBoard::Host.mention_handle(user)
    end
  end

  test "the default display name does not require a name method" do
    config = MessageBoard::Configuration.new
    user = Struct.new(:id).new(9)

    with_message_board_config(config) do
      assert_equal "User 9", MessageBoard::Host.display_name(user)
    end
  end

  test "display name, mention handle, and admin flag come from host callables" do
    assert_equal "Alice Host", MessageBoard::Host.display_name(@alice)
    assert_equal "alice-host", MessageBoard::Host.mention_handle(@alice)
    assert_equal false, MessageBoard::Host.admin?(create_host_user(username: "plain-host", name: "Plain Host"))
    assert_equal true, MessageBoard::Host.admin?(create_host_user(username: "admin-host", name: "Admin Host", admin: true))
  end

  test "display_name renders a missing host user as Former member" do
    assert_equal "Former member", MessageBoard::Host.display_name(nil)
  end

  test "search_users requires an explicit host directory" do
    config = MessageBoard::Configuration.new

    with_message_board_config(config) do
      error = assert_raises(MessageBoard::ConfigurationError) do
        MessageBoard::Host.search_users("alice", @alice)
      end
      assert_match "user_directory", error.message
    end
  end

  test "search_users delegates to the tenant-scoped host directory" do
    results = MessageBoard::Host.search_users("alice", @alice)

    assert_equal [@alice], results
  end

  test "search_users returns an empty list for blank queries" do
    assert_equal [], MessageBoard::Host.search_users("   ", @alice)
  end

  test "an invalid user class raises a configuration error" do
    config = MessageBoard::Configuration.new
    config.user_class_name = "NotARealUserModel"

    with_message_board_config(config) do
      assert_raises(MessageBoard::ConfigurationError) { MessageBoard::Host.user_class }
    end
  end

  test "workspace resolution creates once and reuses the workspace for a host key" do
    first = MessageBoard::Host.workspace(Object.new)
    second = MessageBoard::Host.workspace(Object.new)

    assert_equal first.id, second.id
    assert_equal "sample-workspace", first.host_key
    assert_equal "Sample Workspace", first.name
  end
end
