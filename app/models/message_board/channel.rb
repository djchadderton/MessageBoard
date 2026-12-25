# frozen_string_literal: true

module MessageBoard
  class Channel < ApplicationRecord
    self.table_name = "message_board_channels"

    KINDS = %w[public private direct].freeze
    CREATABLE_KINDS = %w[public private].freeze
    MAX_NAME_LENGTH = 80
    NAME_FORMAT = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/

    belongs_to :workspace, class_name: "MessageBoard::Workspace", inverse_of: :channels
    has_many :memberships, class_name: "MessageBoard::ChannelMembership", inverse_of: :channel, dependent: :destroy
    has_many :messages, class_name: "MessageBoard::Message", inverse_of: :channel, dependent: :destroy

    before_validation :normalize_name

    validates :kind, inclusion: { in: KINDS }
    validates :created_by_id, presence: true
    validates :name, presence: true, unless: :direct_channel?
    validates :name, format: { with: NAME_FORMAT }, length: { maximum: MAX_NAME_LENGTH },
                     uniqueness: { scope: :workspace_id, case_sensitive: false }, allow_nil: true
    validates :dm_key, presence: true, if: :direct_channel?

    scope :listed, -> { where(kind: CREATABLE_KINDS) }
    scope :active, -> { where(archived_at: nil) }
    scope :discoverable, -> { active.where(kind: "public") }

    def public_channel?
      kind == "public"
    end

    def private_channel?
      kind == "private"
    end

    def direct_channel?
      kind == "direct"
    end

    def archived?
      archived_at.present?
    end

    def membership_for(user_id)
      memberships.visible.find_by(user_id: user_id.to_s)
    end

    def member?(user_id)
      memberships.visible.exists?(user_id: user_id.to_s)
    end

    def default_channel?
      workspace.default_channel&.id == id
    end

    # Leaving #general hides the membership so the default-channel
    # subscription does not immediately re-add a user who chose to leave.
    def remove_membership!(membership)
      if default_channel?
        membership.update!(hidden_at: Time.current)
      else
        membership.destroy!
      end
    end


    private

    def normalize_name
      return if name.blank?

      self.name = name.to_s.parameterize.first(MAX_NAME_LENGTH).delete_suffix("-")
    end
  end
end
