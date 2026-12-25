# frozen_string_literal: true

module MessageBoard
  # A chat workspace maps an opaque host key (for example an account ID) to the
  # engine's channels. The default host resolver uses the single key "default".
  class Workspace < ApplicationRecord
    DEFAULT_CHANNEL_NAME = "general"
    DEFAULT_CHANNEL_CREATOR_ID = "system"

    self.table_name = "message_board_workspaces"

    has_many :channels, class_name: "MessageBoard::Channel", inverse_of: :workspace, dependent: :destroy

    validates :host_key, presence: true, uniqueness: true
    validates :name, presence: true

    after_create :ensure_default_channel!

    def self.for_host_key!(host_key, name: "Team chat")
      key = host_key.to_s
      raise ArgumentError, "host_key must not be blank" if key.blank?

      workspace = find_by(host_key: key)
      return workspace if workspace

      create!(host_key: key, name: name.to_s.presence || "Team chat")
    rescue ActiveRecord::RecordNotUnique
      find_by!(host_key: key)
    end

    def default_channel
      channels.listed.find_by(name: DEFAULT_CHANNEL_NAME)
    end

    def ensure_default_channel!
      default_channel || channels.create!(
        kind: "public",
        name: DEFAULT_CHANNEL_NAME,
        created_by_id: DEFAULT_CHANNEL_CREATOR_ID
      )
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      default_channel || raise
    end

    # Subscribes a host user to #general once. Hidden memberships represent
    # users who intentionally left #general, so they are not recreated.
    def subscribe_default_member!(user_id)
      channel = ensure_default_channel!
      existing = channel.memberships.find_by(user_id: user_id.to_s)
      return existing if existing

      channel.memberships.create!(user_id: user_id.to_s)
    rescue ActiveRecord::RecordNotUnique
      channel.memberships.find_by(user_id: user_id.to_s)
    end
  end
end
