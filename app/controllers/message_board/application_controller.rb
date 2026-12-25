# frozen_string_literal: true

module MessageBoard
  class ApplicationController < MessageBoard.config.parent_controller_class
    layout -> { MessageBoard.config.layout }

    helper MessageBoard::ApplicationHelper

    before_action :require_message_board_user!
    before_action :ensure_default_channel_subscription!

    rescue_from MessageBoard::NotAuthenticated, with: :message_board_unauthenticated

    helper_method :chat_current_user, :chat_current_user_id, :chat_workspace,
                  :chat_user, :chat_user_name, :chat_initials,
                  :chat_sidebar_channels, :chat_sidebar_unread_count,
                  :chat_sidebar_mention_count, :chat_sidebar_total_unread,
                  :chat_sidebar_total_mentions

    private

    def chat_current_user
      return @chat_current_user if defined?(@chat_current_user)

      @chat_current_user = MessageBoard::Host.current_user(self)
    end

    def chat_current_user_id
      @chat_current_user_id ||= MessageBoard::Host.user_id_for(chat_current_user)
    end

    def chat_workspace
      @chat_workspace ||= MessageBoard::Host.workspace(self)
    end

    def require_message_board_user!
      chat_current_user
    end

    def ensure_default_channel_subscription!
      chat_workspace.subscribe_default_member!(chat_current_user_id)
    end

    def message_board_unauthenticated
      head :unauthorized
    end

    # Batch loads host users for the IDs used on the current page. Missing IDs
    # stay absent and are rendered as "Former member".
    def load_chat_users(ids)
      @chat_users ||= {}
      missing = Array(ids).map(&:to_s).uniq.reject { |id| id.blank? || @chat_users.key?(id) }
      @chat_users.merge!(MessageBoard::Host.find_users(missing)) if missing.any?
      @chat_users
    end

    def chat_user(user_id)
      (@chat_users || {})[user_id.to_s]
    end

    def chat_user_name(user_id)
      user = chat_user(user_id)
      user ? MessageBoard::Host.display_name(user) : "Former member"
    end

    def chat_initials(name)
      initials = name.to_s.scan(/[[:alnum:]]/).first(2).join.upcase
      initials.presence || "?"
    end

    def load_chat_sidebar
      channels = chat_workspace.channels.listed
        .joins(:memberships)
        .where(message_board_channel_memberships: { user_id: chat_current_user_id, hidden_at: nil })
        .order(:name)
        .distinct
        .to_a

      memberships = ChannelMembership.visible
        .where(user_id: chat_current_user_id, channel_id: channels.map(&:id))
        .index_by(&:channel_id)

      @chat_sidebar_channels = channels
      @chat_sidebar_memberships = memberships
      @chat_sidebar_unread_counts = memberships.transform_values(&:unread_count)
      @chat_sidebar_mention_counts = memberships.transform_values(&:unread_mention_count)
      @chat_sidebar_total_unread = @chat_sidebar_unread_counts.values.sum
      @chat_sidebar_total_mentions = @chat_sidebar_mention_counts.values.sum
    end

    def chat_sidebar_channels
      @chat_sidebar_channels || []
    end

    def chat_sidebar_unread_count(channel)
      (@chat_sidebar_unread_counts || {})[channel.id].to_i
    end

    def chat_sidebar_mention_count(channel)
      (@chat_sidebar_mention_counts || {})[channel.id].to_i
    end

    def chat_sidebar_total_unread
      @chat_sidebar_total_unread.to_i
    end

    def chat_sidebar_total_mentions
      @chat_sidebar_total_mentions.to_i
    end
  end
end
