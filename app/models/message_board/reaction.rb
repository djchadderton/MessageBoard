# frozen_string_literal: true

module MessageBoard
  class Reaction < ApplicationRecord
    self.table_name = "message_board_reactions"

    belongs_to :message, class_name: "MessageBoard::Message", inverse_of: :reactions

    before_validation :normalize_attributes

    validates :user_id, presence: true
    validates :name, presence: true, length: { maximum: 64 }
    validates :name, uniqueness: { scope: [:message_id, :user_id] }

    private

    def normalize_attributes
      self.user_id = user_id.to_s if user_id.present?
      self.name = name.to_s.strip if name.present?
    end
  end
end
