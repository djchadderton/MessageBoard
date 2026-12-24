# frozen_string_literal: true

require "test_helper"
require "rails/generators/test_case"
require "generators/message_board/install/install_generator"

class MessageBoardInstallGeneratorTest < Rails::Generators::TestCase
  tests MessageBoard::Generators::InstallGenerator
  destination File.expand_path("../tmp/generator", __dir__)

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "config/initializers"))
    FileUtils.mkdir_p(File.join(destination_root, "db/migrate"))
    File.write(
      File.join(destination_root, "config/routes.rb"),
      "Rails.application.routes.draw do\n  root \"home#index\"\nend\n"
    )
  end

  test "installs an initializer, copies engine migrations, and mounts the engine" do
    run_generator ["chat"]

    assert_file "config/initializers/message_board.rb" do |content|
      assert_match(/MessageBoard\.configure do \|config\|/, content)
      assert_match(/config\.parent_controller = "ApplicationController"/, content)
      assert_match(/config\.user_class_name = "User"/, content)
      assert_match(/controller\.send\(:current_user\)/, content)
      assert_match(/config\.workspace_key = ->\(_context\) \{ "default" \}/, content)
      assert_match(/# config\.user_directory =/, content)
    end

    assert_file "config/routes.rb" do |content|
      assert_match(/mount MessageBoard::Engine => "\/chat", as: :message_board/, content)
      assert_match(/root "home#index"/, content)
    end

    migrations = Dir[File.join(destination_root, "db/migrate/*_create_message_board_tables.rb")]
    assert_equal 1, migrations.size
    assert_match(/\A\d{14}_create_message_board_tables\.rb\z/, File.basename(migrations.first))
    assert_equal engine_migration_content, File.read(migrations.first)
  end

  test "supports custom mount paths, user classes, and current user methods" do
    run_generator ["/team-chat/", "--user-class=Accounts::User", "--current-user-method=current_user!"]

    assert_file "config/initializers/message_board.rb" do |content|
      assert_match(/config\.user_class_name = "Accounts::User"/, content)
      assert_match(/controller\.send\(:current_user!\)/, content)
    end
    assert_file "config/routes.rb", %r{mount MessageBoard::Engine => "/team-chat", as: :message_board}
  end

  test "installs multiple engine migrations with consecutive unique versions" do
    extra_engine_migration = MessageBoard::Engine.root.join("db/migrate/20990101000000_message_board_test_fixture.rb")
    File.write(extra_engine_migration, "# temporary fixture migration\n")

    run_generator ["chat"]

    installed = Dir[File.join(destination_root, "db/migrate/*.rb")].sort
    versions = installed.map { |file| File.basename(file).to_i }
    assert_equal 2, installed.size
    assert_equal versions.uniq, versions
    assert_equal versions.first + 1, versions.last
    assert_equal "# temporary fixture migration\n",
                 File.read(installed.find { |file| file.end_with?("_message_board_test_fixture.rb") })
  ensure
    FileUtils.rm_f(extra_engine_migration)
  end

  test "running the installer again keeps existing files and adds nothing twice" do
    run_generator ["chat"]
    initializer = File.join(destination_root, "config/initializers/message_board.rb")
    File.write(initializer, "# customized by the host\n")
    migration_count = Dir[File.join(destination_root, "db/migrate/*.rb")].size

    run_generator ["chat"]

    assert_equal "# customized by the host\n", File.read(initializer)
    assert_equal migration_count, Dir[File.join(destination_root, "db/migrate/*.rb")].size

    assert_file "config/routes.rb" do |content|
      assert_equal 1, content.scan("MessageBoard::Engine").size
    end
  end

  test "creates routes.rb when the host does not have one" do
    FileUtils.rm_f(File.join(destination_root, "config/routes.rb"))

    run_generator ["chat"]

    assert_file "config/routes.rb" do |content|
      assert_match(/Rails\.application\.routes\.draw do/, content)
      assert_match(/mount MessageBoard::Engine => "\/chat", as: :message_board/, content)
    end
  end

  test "rejects invalid user class and current user method options" do
    errors = capture(:stderr) do
      assert_exit_status(1) { run_generator ["chat", "--user-class=not a constant"] }
    end
    assert_match(/--user-class must be a constant name/, errors)

    errors = capture(:stderr) do
      assert_exit_status(1) { run_generator ["chat", "--current-user-method=not a method"] }
    end
    assert_match(/--current-user-method must be a valid Ruby method name/, errors)

    assert_not File.exist?(File.join(destination_root, "config/initializers/message_board.rb"))
    assert_empty Dir[File.join(destination_root, "db/migrate/*")]
    assert_equal 0, File.read(File.join(destination_root, "config/routes.rb")).scan("MessageBoard::Engine").size
  end

  test "rejects a blank mount path before writing any files" do
    errors = capture(:stderr) do
      assert_exit_status(1) { run_generator ["///"] }
    end

    assert_match(/The mount path cannot be blank/, errors)
    assert_not File.exist?(File.join(destination_root, "config/initializers/message_board.rb"))
    assert_empty Dir[File.join(destination_root, "db/migrate/*")]
    assert_equal 0, File.read(File.join(destination_root, "config/routes.rb")).scan("MessageBoard::Engine").size
  end

  private

  def assert_exit_status(expected_status)
    exception = assert_raises(SystemExit) { yield }
    assert_equal expected_status, exception.status
  end

  def engine_migration_content
    @engine_migration_content ||= File.read(
      MessageBoard::Engine.root.join("db/migrate/20261224000001_create_message_board_tables.rb")
    )
  end
end
