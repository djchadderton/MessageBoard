# frozen_string_literal: true

module MessageBoard
  class Message < ApplicationRecord
    self.table_name = "message_board_messages"

    MAX_BODY_LENGTH = 4000

    belongs_to :channel, class_name: "MessageBoard::Channel", inverse_of: :messages
    belongs_to :parent, class_name: "MessageBoard::Message", optional: true, inverse_of: :replies
    has_many :replies, class_name: "MessageBoard::Message", foreign_key: :parent_id,
                       inverse_of: :parent, dependent: :destroy
    has_many :reactions, class_name: "MessageBoard::Reaction", inverse_of: :message, dependent: :destroy
    has_many :mentions, class_name: "MessageBoard::Mention", inverse_of: :message, dependent: :destroy

    before_validation :normalize_body
    after_save :sync_mentions!, if: :saved_change_to_body?

    validates :user_id, presence: true
    validates :body, presence: true, length: { maximum: MAX_BODY_LENGTH }
    validate :parent_must_be_in_the_same_channel
    validate :parent_must_be_a_top_level_message

    scope :top_level, -> { where(parent_id: nil) }
    scope :visible, -> { where(deleted_at: nil) }

    def mentions_user?(user_id)
      target = user_id.to_s
      if mentions.loaded?
        mentions.any? { |mention| mention.user_id == target }
      else
        mentions.exists?(user_id: target)
      end
    end

    def root?
      parent_id.nil?
    end

    def edited?
      edited_at.present?
    end

    def deleted?
      deleted_at.present?
    end

    private

    def normalize_body
      self.body = body.to_s.gsub(/\r\n?/, "\n").strip if body.present?
    end

    def sync_mentions!
      user_ids = MentionResolver.new(self).user_ids
      if user_ids.empty?
        mentions.delete_all
        return
      end

      mentions.where.not(user_id: user_ids).delete_all
      existing_ids = mentions.pluck(:user_id)
      (user_ids - existing_ids).each { |user_id| mentions.create!(user_id: user_id) }
    end

    def parent_must_be_in_the_same_channel
      return if parent.nil? || parent.channel_id == channel_id

      errors.add(:parent, "must belong to the same channel")
    end

    def parent_must_be_a_top_level_message
      return if parent.nil? || parent.parent_id.nil?

      errors.add(:parent, "must be a top-level message")
    end
  end
end
