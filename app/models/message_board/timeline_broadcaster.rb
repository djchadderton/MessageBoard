# frozen_string_literal: true

module MessageBoard
  # Renders and broadcasts new timeline messages over Turbo Streams.
  # Broadcasting uses the channel timeline stream; the TimelineChannel
  # authorizes each subscriber before it can receive these updates.
  class TimelineBroadcaster
    MESSAGE_LIST_ID = "message-list"
    EMPTY_LIST_ID = "message-list-empty"
    STREAM_KEY = :timeline

    class << self
      def message_created(message)
        return unless message.root?
        return if message.deleted?

        Turbo::StreamsChannel.broadcast_stream_to(
          message.channel,
          STREAM_KEY,
          content: stream_content(message)
        )
      end

      private

      def stream_content(message)
        remove_empty = %(<turbo-stream action="remove" target="#{EMPTY_LIST_ID}"></turbo-stream>)
        append_message = %(<turbo-stream action="append" target="#{MESSAGE_LIST_ID}"><template>#{rendered_message(message)}</template></turbo-stream>)
        remove_empty + append_message
      end

      def rendered_message(message)
        MessageBoard::ApplicationController.render(
          partial: "message_board/messages/message",
          formats: [:html],
          locals: {
            message: message,
            author_name: author_name_for(message),
            mentioned_user_ids: mentioned_user_ids_for(message),
            tagged_current_user: false
          }
        )
      end

      def author_name_for(message)
        user = MessageBoard::Host.find_users([message.user_id])[message.user_id.to_s]
        MessageBoard::Host.display_name(user)
      end

      def mentioned_user_ids_for(message)
        if message.mentions.loaded?
          message.mentions.map(&:user_id)
        else
          message.mentions.pluck(:user_id)
        end
      end
    end
  end
end
