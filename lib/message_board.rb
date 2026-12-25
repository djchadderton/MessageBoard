# frozen_string_literal: true

require "message_board/version"
require "message_board/configuration"
require "message_board/host"
require "message_board/engine"

module MessageBoard
  class NotAuthenticated < StandardError; end
  class ConfigurationError < StandardError; end

  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield config
    end

    # Useful in tests and for hosts that change identity configuration at runtime.
    def reset_configuration!
      @config = Configuration.new
    end

    # Returns pending unread and unread tagged (mentioned) message counts for a
    # host user across the channels they belong to in a workspace. Pass
    # workspace_key when the host knows the tenant key, or context when the
    # configured workspace_key callable needs a request/account object.
    def unread_counts_for(user, workspace_key: nil, context: nil)
      raise ArgumentError, "user must not be nil" if user.nil?

      user_id = user.respond_to?(:id) ? Host.user_id_for(user) : user.to_s
      workspace = if workspace_key.nil?
        Host.workspace(context)
      else
        Workspace.find_by(host_key: workspace_key.to_s)
      end
      return { unread: 0, tagged: 0 } if workspace.nil?

      workspace.subscribe_default_member!(user_id)
      memberships = ChannelMembership.visible
        .joins(:channel)
        .where(user_id: user_id, message_board_channels: { workspace_id: workspace.id })
        .to_a
      {
        unread: memberships.sum(&:unread_count),
        tagged: memberships.sum(&:unread_mention_count)
      }
    end
  end
end
