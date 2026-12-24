# frozen_string_literal: true

require "rails/generators"

module MessageBoard
  module Generators
    class InstallGenerator < Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      desc "Install MessageBoard into a Rails application."

      def self.exit_on_failure?
        true
      end

      argument :mount_path, type: :string, default: "chat",
                            desc: "URL path where the engine will be mounted (default: chat)"

      class_option :user_class, type: :string, default: "User",
                                desc: "Name of the host application's user model"
      class_option :current_user_method, type: :string, default: "current_user",
                                         desc: "Controller method that returns the signed-in host user"

      def validate_options!
        normalized_mount_path

        user_class = options[:user_class].to_s
        unless user_class.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
          raise Thor::Error, "--user-class must be a constant name such as User or Accounts::User."
        end

        method_name = options[:current_user_method].to_s
        unless method_name.match?(/\A[a-zA-Z_]\w*[?!]?\z/)
          raise Thor::Error, "--current-user-method must be a valid Ruby method name."
        end
      end

      def create_initializer
        if File.exist?(initializer_path)
          say_status :skip, "config/initializers/message_board.rb already exists", :yellow
        else
          template "initializer.rb.erb", "config/initializers/message_board.rb"
        end
      end

      def install_migrations
        migration_dir = File.join(destination_root, "db/migrate")
        engine_migrations = Dir[File.join(MessageBoard::Engine.root, "db/migrate", "*.rb")].sort
        existing_versions = Dir[File.join(migration_dir, "[0-9]*_*.rb")].map { |file| File.basename(file).to_i }
        base_version = [Time.now.utc.strftime("%Y%m%d%H%M%S").to_i, existing_versions.max.to_i + 1].max

        engine_migrations.each_with_index do |source, index|
          migration_name = File.basename(source).sub(/\A\d+_/, "")

          if installed_migration?(migration_dir, migration_name)
            say_status :skip, "#{migration_name} is already installed", :yellow
            next
          end

          create_file "db/migrate/#{base_version + index}_#{migration_name}", File.read(source)
        end
      end

      def mount_engine
        routes_path = File.join(destination_root, "config/routes.rb")

        unless File.exist?(routes_path)
          create_file "config/routes.rb", "Rails.application.routes.draw do\nend\n"
        end

        if File.read(routes_path).include?("MessageBoard::Engine")
          say_status :skip, "MessageBoard::Engine is already mounted", :yellow
          return
        end

        route %(mount MessageBoard::Engine => "#{normalized_mount_path}", as: :message_board)
      end

      def show_next_steps
        say ""
        say "MessageBoard is installed.", :green
        say "  1. Review config/initializers/message_board.rb and match the host user configuration."
        say "  2. Run bin/rails db:migrate."
        say "  3. Visit #{normalized_mount_path} while signed in through the host application."
        say ""
      end

      private

      def normalized_mount_path
        path = mount_path.to_s.strip.gsub(%r{\A/+}, "").gsub(%r{/+}, "")
        raise Thor::Error, "The mount path cannot be blank." if path.empty?

        "/#{path}"
      end

      def initializer_path
        File.join(destination_root, "config/initializers/message_board.rb")
      end

      def installed_migration?(migration_dir, migration_name)
        Dir[File.join(migration_dir, "[0-9]*_#{migration_name}")].any?
      end
    end
  end
end
