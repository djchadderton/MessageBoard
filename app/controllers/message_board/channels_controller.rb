# frozen_string_literal: true

module MessageBoard
  class ChannelsController < ApplicationController
    before_action :load_chat_sidebar, only: %i[index show new]

    def index
      @discoverable_channels = chat_workspace.channels.discoverable
        .where.not(id: chat_sidebar_channels.map(&:id))
        .order(:name)
    end

    def show
      @channel = chat_workspace.channels.listed.find(params[:id])
      @membership = @channel.membership_for(chat_current_user_id)

      if @membership.nil?
        raise ActiveRecord::RecordNotFound unless @channel.public_channel? && !@channel.archived?
      end

      @messages = @channel.messages.top_level.visible.includes(:mentions).order(:id).last(50)
      @unread_message_id = @messages.find { |message| @membership&.unread_message?(message) }&.id
      @has_unread_messages = chat_sidebar_unread_count(@channel).positive?
      load_chat_users(@messages.map(&:user_id))
      @member_count = @channel.memberships.count
      @message = Message.new
    end

    def new
      @channel = chat_workspace.channels.new(kind: "public")
    end

    def create
      @channel = chat_workspace.channels.new(create_channel_params)
      @channel.created_by_id = chat_current_user_id

      Channel.transaction do
        @channel.save!
        @channel.memberships.create!(user_id: chat_current_user_id)
      end

      redirect_to channel_path(@channel), notice: "Channel created.", status: :see_other
    rescue ActiveRecord::RecordInvalid
      load_chat_sidebar
      render :new, status: :unprocessable_entity
    end

    private

    def create_channel_params
      attributes = params.require(:channel).permit(:name, :topic, :kind)
      attributes[:kind] = "public" unless Channel::CREATABLE_KINDS.include?(attributes[:kind])
      attributes
    end
  end
end
