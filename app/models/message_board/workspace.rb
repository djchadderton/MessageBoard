# frozen_string_literal: true

module MessageBoard
  # A chat workspace maps an opaque host key (for example an account ID) to the
  # engine's channels. The default host resolver uses the single key "default".
  class Workspace < ApplicationRecord
    self.table_name = "message_board_workspaces"

    has_many :channels, class_name: "MessageBoard::Channel", inverse_of: :workspace, dependent: :destroy

    validates :host_key, presence: true, uniqueness: true
    validates :name, presence: true

    def self.for_host_key!(host_key, name: "Team chat")
      key = host_key.to_s
      raise ArgumentError, "host_key must not be blank" if key.blank?

      workspace = find_by(host_key: key)
      return workspace if workspace

      create!(host_key: key, name: name.to_s.presence || "Team chat")
    rescue ActiveRecord::RecordNotUnique
      find_by!(host_key: key)
    end
  end
end
