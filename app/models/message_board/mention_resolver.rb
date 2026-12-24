# frozen_string_literal: true

module MessageBoard
  # Resolves @handle and @channel tokens in a message body to host user IDs.
  # Mentions of current channel members work without a host directory; other
  # handles are resolved through the tenant-scoped user_directory when present.
  class MentionResolver
    CHANNEL_HANDLE = "channel"
    TOKEN_PATTERN = /(?<![[:alnum:]_@])@([[:alnum:]](?:[[:alnum:]_.-]*[[:alnum:]_])?)/

    class << self
      def handles_in(body)
        body.to_s.scan(TOKEN_PATTERN).flatten.uniq(&:downcase)
      end
    end

    def initialize(message)
      @message = message
      @channel = message.channel
      @author_id = message.user_id.to_s
    end

    def user_ids
      handles = self.class.handles_in(@message.body)
      return [] if handles.empty?

      user_ids = []
      if handles.any? { |handle| handle.casecmp?(CHANNEL_HANDLE) }
        user_ids.concat(channel_member_ids)
      end

      direct_handles = handles.reject { |handle| handle.casecmp?(CHANNEL_HANDLE) }
      user_ids.concat(direct_user_ids(direct_handles)) if direct_handles.any?

      user_ids.map(&:to_s).uniq - [@author_id]
    end

    private

    def channel_member_ids
      @channel_member_ids ||= @channel.memberships.visible.pluck(:user_id)
    end

    def direct_user_ids(handles)
      remaining = handles.dup
      matches = {}

      MessageBoard::Host.find_users(channel_member_ids).each_value do |user|
        handle = MessageBoard::Host.mention_handle(user).to_s
        next if handle.blank?

        token = take_handle(remaining, handle)
        matches[token] = MessageBoard::Host.user_id_for(user) if token
      end

      resolve_from_directory(remaining, matches) if remaining.any?
      matches.values
    end

    def resolve_from_directory(handles, matches)
      return unless MessageBoard::Host.directory_configured?

      author = MessageBoard::Host.find_users([@author_id])[@author_id]
      return if author.nil?

      handles.each do |token|
        user = MessageBoard::Host.search_users(token, author).find do |candidate|
          MessageBoard::Host.mention_handle(candidate).to_s.casecmp?(token)
        end
        matches[token] = MessageBoard::Host.user_id_for(user) if user
      rescue MessageBoard::ConfigurationError
        next
      end
    end

    def take_handle(remaining, handle)
      index = remaining.index { |token| token.casecmp?(handle) }
      return nil if index.nil?

      remaining.delete_at(index)
    end
  end
end
