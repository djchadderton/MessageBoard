# frozen_string_literal: true

module MessageBoard
  class ChannelMembersController < ApplicationController
    before_action :set_channel
    before_action :authorize_member_list_access!
    before_action :require_global_admin!, only: %i[create destroy]
    before_action :set_target_membership, only: :destroy
    before_action :load_chat_sidebar, only: :index

    def index
      @memberships = @channel.memberships.visible.order(:id).to_a
      load_chat_users(@memberships.map(&:user_id))

      @directory_configured = MessageBoard::Host.directory_configured?
      @query = params[:q].to_s.strip
      @search_results = []
      return unless @global_admin && @directory_configured && @query.present?

      member_ids = @memberships.map(&:user_id)
      @search_results = MessageBoard::Host.search_users(@query, chat_current_user)
        .uniq { |user| MessageBoard::Host.user_id_for(user) }
        .reject { |user| member_ids.include?(MessageBoard::Host.user_id_for(user)) }
    rescue MessageBoard::ConfigurationError => error
      @directory_configured = false
      @directory_error = error.message
    end

    def create
      unless MessageBoard::Host.directory_configured?
        redirect_to channel_members_path(@channel),
                    alert: directory_not_configured_alert,
                    status: :see_other
        return
      end

      user_id = params[:user_id].to_s.strip
      user = user_id.present? ? MessageBoard::Host.find_users([user_id])[user_id] : nil

      if user.nil?
        redirect_to channel_members_path(@channel),
                    alert: "Could not find that user in the host application.",
                    status: :see_other
        return
      end

      if @channel.member?(user_id)
        redirect_to channel_members_path(@channel),
                    notice: "#{MessageBoard::Host.display_name(user)} is already a member of ##{@channel.name}.",
                    status: :see_other
        return
      end

      @channel.memberships.create!(
        user_id: user_id,
        last_read_message_id: @channel.messages.maximum(:id)
      )
      redirect_to channel_members_path(@channel),
                  notice: "#{MessageBoard::Host.display_name(user)} was added to ##{@channel.name}.",
                  status: :see_other
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      redirect_to channel_members_path(@channel),
                  notice: "That user is already a member of ##{@channel.name}.",
                  status: :see_other
    end

    def destroy
      target_user_id = @target_membership.user_id
      member_name = display_name_for(target_user_id)
      @channel.remove_membership!(@target_membership)

      if target_user_id == chat_current_user_id
        redirect_to channels_path, notice: "You left ##{@channel.name}.", status: :see_other
      else
        redirect_to channel_members_path(@channel),
                    notice: "#{member_name} was removed from ##{@channel.name}.",
                    status: :see_other
      end
    end

    private

    def set_channel
      @channel = chat_workspace.channels.listed.find(params[:channel_id])
    end

    def authorize_member_list_access!
      @global_admin = MessageBoard::Host.admin?(chat_current_user)
      @membership = @channel.membership_for(chat_current_user_id)
      public_view = @channel.public_channel? && !@channel.archived?
      raise ActiveRecord::RecordNotFound if @membership.nil? && !@global_admin && !public_view
    end

    def require_global_admin!
      return if @global_admin

      redirect_to channel_members_path(@channel),
                  alert: "Only admins can manage channel members.",
                  status: :see_other
    end

    def set_target_membership
      @target_membership = @channel.memberships.visible.find(params[:id])
    end

    def display_name_for(user_id)
      user = MessageBoard::Host.find_users([user_id])[user_id.to_s]
      user ? MessageBoard::Host.display_name(user) : "Former member"
    end

    def directory_not_configured_alert
      "Adding channel members requires MessageBoard.config.user_directory to be configured."
    end
  end
end
