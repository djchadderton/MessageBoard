# frozen_string_literal: true

module MessageBoard
  class ChannelMembershipsController < ApplicationController
    before_action :set_member_channel, only: :destroy

    # Joining is self-service only for active public channels. Private channel
    # membership is added by global admins through channel member management.
    def create
      channel = chat_workspace.channels.discoverable.find(params[:channel_id])
      membership = channel.memberships.find_by(user_id: chat_current_user_id)

      if membership&.hidden_at.present?
        membership.update!(hidden_at: nil, last_read_message_id: channel.messages.maximum(:id))
      elsif membership.nil?
        channel.memberships.create!(
          user_id: chat_current_user_id,
          last_read_message_id: channel.messages.maximum(:id)
        )
      end

      redirect_to channel_path(channel), status: :see_other
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      redirect_to channel_path(channel), status: :see_other
    end

    def destroy
      @channel.remove_membership!(@membership)
      redirect_to channels_path, notice: "You left ##{@channel.name}.", status: :see_other
    end

    def read
      channel = chat_workspace.channels.listed.find(params[:channel_id])
      membership = channel.membership_for(chat_current_user_id)

      if membership.nil?
        raise ActiveRecord::RecordNotFound unless channel.public_channel? && !channel.archived?

        head :no_content
        return
      end

      membership.mark_read!
      @channel = channel
      @membership = membership
      load_chat_sidebar

      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.replace(
            "mb-sidebar",
            partial: "message_board/channels/sidebar",
            locals: { channel: channel }
          )
        end
        format.html { redirect_to channel_path(channel), status: :see_other }
        format.json do
          render json: {
            unread: membership.unread_count,
            tagged: membership.unread_mention_count,
            total_unread: chat_sidebar_total_unread,
            total_tagged: chat_sidebar_total_mentions
          }
        end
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
