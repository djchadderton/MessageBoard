# frozen_string_literal: true

module MessageBoard
  class MentionSuggestionsController < ApplicationController
    MAX_RESULTS = 8

    def index
      @channel = chat_workspace.channels.listed.find(params[:channel_id])
      authorize_channel_access!

      query = params[:q].to_s.strip.delete_prefix("@")
      suggestions = []
      if channel_handle_matches?(query)
        suggestions << {
          id: MentionResolver::CHANNEL_HANDLE,
          handle: MentionResolver::CHANNEL_HANDLE,
          name: "All channel members",
          kind: "channel"
        }
      end
      suggestions.concat(user_suggestions(query))
      render json: { suggestions: suggestions.first(MAX_RESULTS) }
    end

    private

    def authorize_channel_access!
      membership = @channel.membership_for(chat_current_user_id)
      return if @channel.public_channel? && !@channel.archived?
      raise ActiveRecord::RecordNotFound if @channel.archived? || membership.nil? || membership.hidden_at.present?
    end

    def channel_handle_matches?(query)
      query.blank? || MentionResolver::CHANNEL_HANDLE.include?(query.downcase)
    end

    def user_suggestions(query)
      normalized = query.downcase
      candidate_users(query)
        .select { |user| matches_query?(user, normalized) }
        .sort_by { |user| [match_rank(user, normalized), mention_handle(user).downcase] }
        .first(MAX_RESULTS)
        .map do |user|
          {
            id: MessageBoard::Host.user_id_for(user),
            handle: mention_handle(user),
            name: MessageBoard::Host.display_name(user),
            kind: "user"
          }
        end
    end

    def candidate_users(query)
      users = {}
      member_ids = @channel.memberships.visible.pluck(:user_id)
      MessageBoard::Host.find_users(member_ids).each { |id, user| users[id] = user }

      if query.present? && MessageBoard::Host.directory_configured?
        begin
          MessageBoard::Host.search_users(query, chat_current_user).each do |user|
            users[MessageBoard::Host.user_id_for(user)] ||= user
          end
        rescue MessageBoard::ConfigurationError
          # Member suggestions still work if the host directory is unavailable.
        end
      end

      users.delete(chat_current_user_id)
      users.values
    end

    def matches_query?(user, query)
      return true if query.blank?

      mention_handle(user).downcase.include?(query) ||
        MessageBoard::Host.display_name(user).downcase.include?(query)
    end

    def match_rank(user, query)
      return 0 if query.blank?

      handle = mention_handle(user).downcase
      name = MessageBoard::Host.display_name(user).downcase
      return 0 if handle.start_with?(query)
      return 1 if name.split.any? { |part| part.start_with?(query) }

      2
    end

    def mention_handle(user)
      MessageBoard::Host.mention_handle(user).to_s
    end
  end
end
