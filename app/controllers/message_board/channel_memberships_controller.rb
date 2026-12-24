# frozen_string_literal: true

module MessageBoard
  class ChannelMembershipsController < ApplicationController
    before_action :set_member_channel, only: :destroy

    # Joining is self-service only for active public channels. Private channel
    # membership is added by its admins through a separate flow.
    def create
      channel = chat_workspace.channels.discoverable.find(params[:channel_id])

      unless channel.member?(chat_current_user_id)
        channel.memberships.create!(
          user_id: chat_current_user_id,
          role: "member",
          last_read_message_id: channel.messages.maximum(:id)
        )
      end

      redirect_to channel_path(channel), status: :see_other
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      redirect_to channel_path(channel), status: :see_other
    end

    def destroy
      if @membership.admin? && @channel.memberships.admin.count <= 1
        redirect_to channel_path(@channel), alert: "Promote another admin before leaving ##{@channel.name}.", status: :see_other
      else
        @membership.destroy!
        redirect_to channels_path, notice: "You left ##{@channel.name}.", status: :see_other
      end
    end

    private

    def set_member_channel
      @channel = chat_workspace.channels.listed.find(params[:channel_id])
      @membership = @channel.membership_for(chat_current_user_id)
      raise ActiveRecord::RecordNotFound if @membership.nil?
    end
  end
end
