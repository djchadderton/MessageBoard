# frozen_string_literal: true

module MessageBoard
  class MessagesController < ApplicationController
    def create
      channel = chat_workspace.channels.listed.find(params[:channel_id])
      membership = channel.membership_for(chat_current_user_id)
      membership = nil if membership&.hidden_at.present?

      if channel.public_channel?
        raise ActiveRecord::RecordNotFound if membership.nil? && channel.archived?
      elsif membership.nil?
        raise ActiveRecord::RecordNotFound
      end

      if channel.archived?
        redirect_to channel_path(channel), alert: "##{channel.name} is archived and is read-only.", status: :see_other
        return
      end

      message = channel.messages.new(user_id: chat_current_user_id, body: message_params[:body])

      if message.save
        membership&.mark_read!(message.id)
        MessageBoard::TimelineBroadcaster.message_created(message)
        redirect_to channel_path(channel, anchor: "message-#{message.id}"), status: :see_other
      else
        redirect_to channel_path(channel), alert: message.errors.full_messages.to_sentence, status: :see_other
      end
    end

    private

    def message_params
      params.require(:message).permit(:body)
    end
  end
end
