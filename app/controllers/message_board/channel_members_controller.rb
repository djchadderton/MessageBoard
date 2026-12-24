# frozen_string_literal: true

module MessageBoard
  class ChannelMembersController < ApplicationController
    before_action :set_channel
    before_action :set_membership
    before_action :require_channel_admin!, only: %i[create update destroy]
    before_action :set_target_membership, only: %i[update destroy]
    before_action :load_chat_sidebar, only: :index

    def index
      @memberships = @channel.memberships.visible
        .order(Arel.sql("CASE WHEN role = 'admin' THEN 0 ELSE 1 END"), :id)
        .to_a
      load_chat_users(@memberships.map(&:user_id))

      @admin_count = @memberships.count(&:admin?)
      @directory_configured = MessageBoard::Host.directory_configured?
      @query = params[:q].to_s.strip
      @search_results = []
      return unless @membership.admin? && @directory_configured && @query.present?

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
        role: "member",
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

    def update
      role = requested_role

      unless ChannelMembership::ROLES.include?(role)
        redirect_to channel_members_path(@channel),
                    alert: "Choose either member or admin for the channel role.",
                    status: :see_other
        return
      end

      if role == "member" && @target_membership.last_admin?
        redirect_to channel_members_path(@channel),
                    alert: "Promote another admin before demoting the last admin of ##{@channel.name}.",
                    status: :see_other
        return
      end

      member_name = display_name_for(@target_membership.user_id)

      if @target_membership.role == role
        redirect_to channel_members_path(@channel),
                    notice: "#{member_name} is already #{role_article(role)} of ##{@channel.name}.",
                    status: :see_other
        return
      end

      @target_membership.update!(role: role)
      redirect_to channel_members_path(@channel),
                  notice: "#{member_name} is now #{role_article(role)} of ##{@channel.name}.",
                  status: :see_other
    rescue ActiveRecord::RecordInvalid
      redirect_to channel_members_path(@channel),
                  alert: "Could not update that member's role.",
                  status: :see_other
    end

    def destroy
      if @target_membership.last_admin?
        redirect_to channel_members_path(@channel),
                    alert: "Promote another admin before removing the last admin of ##{@channel.name}.",
                    status: :see_other
        return
      end

      target_user_id = @target_membership.user_id
      member_name = display_name_for(target_user_id)
      @target_membership.destroy!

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

    def set_membership
      @membership = @channel.membership_for(chat_current_user_id)
      raise ActiveRecord::RecordNotFound if @membership.nil?
    end

    def set_target_membership
      @target_membership = @channel.memberships.find(params[:id])
    end

    def require_channel_admin!
      return if @membership.admin?

      redirect_to channel_members_path(@channel),
                  alert: "Only channel admins can manage members.",
                  status: :see_other
    end

    def requested_role
      role = params[:role]
      role = params.dig(:member, :role) if role.blank?
      role.to_s.strip
    end

    def display_name_for(user_id)
      user = MessageBoard::Host.find_users([user_id])[user_id.to_s]
      user ? MessageBoard::Host.display_name(user) : "Former member"
    end

    def role_article(role)
      role == "admin" ? "an admin" : "a member"
    end

    def directory_not_configured_alert
      "Adding channel members requires MessageBoard.config.user_directory to be configured."
    end
  end
end
