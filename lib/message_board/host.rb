# frozen_string_literal: true

module MessageBoard
  # Thin boundary between the engine and the host application's accounts.
  # Nothing in the engine writes to or monkey-patches host user records.
  module Host
    module_function

    def config
      MessageBoard.config
    end

    def current_user(controller)
      user = config.current_user&.call(controller)
      raise NotAuthenticated, "No host user could be resolved for this request." if user.nil?

      user
    end

    def cable_current_user(connection)
      user = config.cable_current_user&.call(connection)
      raise NotAuthenticated, "No host user could be resolved for this Action Cable connection." if user.nil?

      user
    end

    def user_id_for(user)
      raise ConfigurationError, "The host user object does not respond to #id." unless user.respond_to?(:id)

      user.id.to_s
    end

    def user_class
      name = config.user_class_name.to_s
      raise ConfigurationError, "MessageBoard.config.user_class_name is blank." if name.blank?

      klass = name.safe_constantize
      unless klass && klass.respond_to?(:where) && klass.respond_to?(:primary_key)
        raise ConfigurationError, "MessageBoard.config.user_class_name=#{name.inspect} is not an ActiveRecord model."
      end

      klass
    end

    # Returns a hash keyed by the string form of each user's primary key.
    # Missing IDs are simply absent from the result.
    def find_users(ids)
      ids = Array(ids).map(&:to_s).uniq.reject(&:blank?)
      return {} if ids.empty?

      klass = user_class
      primary_key = klass.primary_key

      klass.where(primary_key => ids).each_with_object({}) do |user, users|
        users[user.public_send(primary_key).to_s] = user
      end
    end

    # Hosts must scope this query to the current user's workspace/tenant.
    def search_users(query, current_user)
      query = query.to_s.strip
      return [] if query.blank?

      directory = config.user_directory
      raise ConfigurationError, directory_not_configured_message if directory.nil?

      directory.call(query, current_user).to_a.first(25)
    end

    def directory_configured?
      !config.user_directory.nil?
    end

    def workspace(context)
      key = config.workspace_key.call(context).to_s
      raise ConfigurationError, "MessageBoard workspace key resolved to a blank value." if key.blank?

      name = config.workspace_name.call(context).to_s.presence || "Team chat"
      Workspace.for_host_key!(key, name: name)
    end

    def display_name(user)
      return "Former member" if user.nil?

      value = config.display_name&.call(user)
      value.to_s.presence || Configuration::DEFAULT_DISPLAY_NAME.call(user)
    end

    def mention_handle(user)
      return nil if user.nil?

      value = config.mention_handle&.call(user)
      value.to_s.strip.delete_prefix("@").presence ||
        Configuration::DEFAULT_MENTION_HANDLE.call(user).to_s.strip.delete_prefix("@")
    end

    def avatar_url(user)
      return nil if user.nil?

      config.avatar_url&.call(user).to_s.presence
    end

    def admin?(user)
      return false if user.nil?

      !!config.admin_check&.call(user)
    end

    def directory_not_configured_message
      "MessageBoard.config.user_directory is not configured. Add a lambda that searches only " \
        "the users in the current user's workspace/tenant."
    end
  end
end
