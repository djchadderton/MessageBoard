# frozen_string_literal: true

module MessageBoard
  # The host application owns identity. These callables are the only places
  # where the engine reads from or resolves the host's user records.
  class Configuration
    DEFAULT_DISPLAY_NAME = lambda do |user|
      %i[full_name name display_name username login email].each do |attribute|
        next unless user.respond_to?(attribute)

        value = user.public_send(attribute)
        return value.to_s if value.present?
      end

      "User #{user.respond_to?(:id) ? user.id : "unknown"}"
    end

    DEFAULT_MENTION_HANDLE = lambda do |user|
      %i[username handle login].each do |attribute|
        next unless user.respond_to?(attribute)

        value = user.public_send(attribute)
        return value.to_s if value.present?
      end

      "user-#{user.respond_to?(:id) ? user.id : "unknown"}"
    end

    attr_accessor :parent_controller, :layout, :user_class_name,
                  :current_user, :cable_current_user,
                  :workspace_key, :workspace_name,
                  :display_name, :mention_handle, :avatar_url,
                  :user_directory, :admin_check

    def initialize
      @parent_controller = "ActionController::Base"
      @layout = "message_board/application"
      @user_class_name = "User"

      @current_user = ->(controller) { controller.send(:current_user) if controller.respond_to?(:current_user, true) }
      @cable_current_user = ->(connection) { connection.send(:current_user) if connection.respond_to?(:current_user, true) }

      # Both resolvers may be called with either an HTTP controller or an
      # Action Cable connection, so multi-tenant hosts can resolve the same
      # workspace from either context.
      @workspace_key = ->(_context) { "default" }
      @workspace_name = ->(_context) { "Team chat" }

      @display_name = DEFAULT_DISPLAY_NAME
      @mention_handle = DEFAULT_MENTION_HANDLE
      @avatar_url = ->(_user) { nil }
      @admin_check = ->(_user) { false }

      # Deliberately nil: there is no safe unscoped default across host apps.
      @user_directory = nil
    end

    def parent_controller_class
      return parent_controller if parent_controller.is_a?(Class)

      parent_controller.to_s.constantize
    end
  end
end
