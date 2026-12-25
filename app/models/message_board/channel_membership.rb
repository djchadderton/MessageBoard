# frozen_string_literal: true

module MessageBoard
  class ChannelMembership < ApplicationRecord
    self.table_name = "message_board_channel_memberships"

    belongs_to :channel, class_name: "MessageBoard::Channel", inverse_of: :memberships

    before_validation :normalize_attributes

    validates :user_id, presence: true, uniqueness: { scope: :channel_id }

    scope :visible, -> { where(hidden_at: nil) }

    # Root messages written by someone else after the read cursor. Thread
    # replies are counted separately once threading is implemented.
    def unread_messages
      scope = channel.messages.top_level.visible
        .where.not(message_board_messages: { user_id: user_id })
      scope = scope.where("message_board_messages.id > ?", last_read_message_id) if last_read_message_id
      scope
    end

    def unread_count
      unread_messages.count
    end

    def unread_message?(message)
      return false if message.nil?
      return false unless message.parent_id.nil? && message.deleted_at.nil?
      return false if message.user_id.to_s == user_id.to_s
      return true if last_read_message_id.nil?

      message.id > last_read_message_id
    end

    # Unread messages that mention this user directly or through @channel.
    def unread_mention_count
      unread_messages.joins(:mentions)
        .where(message_board_mentions: { user_id: user_id })
        .distinct
        .count
    end
    alias_method :unread_tagged_count, :unread_mention_count

    def unread_counts
      { unread: unread_count, tagged: unread_mention_count }
    end

    # Moves the cursor forward only. Passing no message marks everything
    # currently in the channel as read.
    def mark_read!(message_id = nil)
      latest = message_id&.to_i || channel.messages.maximum(:id)
      return false if latest.nil? || latest.zero?
      return false if last_read_message_id && last_read_message_id >= latest

      update_column(:last_read_message_id, latest)
      true
    end

    private

    def normalize_attributes
      self.user_id = user_id.to_s if user_id.present?
    end
  end
end
