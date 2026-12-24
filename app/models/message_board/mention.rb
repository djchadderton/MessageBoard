# frozen_string_literal: true

module MessageBoard
  class Mention < ApplicationRecord
    self.table_name = "message_board_mentions"

    belongs_to :message, class_name: "MessageBoard::Message", inverse_of: :mentions

    before_validation :normalize_user_id

    validates :user_id, presence: true, uniqueness: { scope: :message_id }

    private

    def normalize_user_id
      self.user_id = user_id.to_s if user_id.present?
    end
  end
end
