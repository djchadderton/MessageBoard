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
    def unread_count
      scope = channel.messages.top_level.where(deleted_at: nil).where.not(user_id: user_id)
      scope = scope.where("id > ?", last_read_message_id) if last_read_message_id
      scope.count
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
