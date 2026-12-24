# frozen_string_literal: true

module MessageBoard
  module ApplicationHelper
    def chat_relative_time(time)
      return "" if time.nil?

      tag.time(
        "#{time_ago_in_words(time)} ago",
        datetime: time.iso8601,
        title: time.utc.strftime("%b %-d, %Y at %H:%M UTC")
      )
    end

    def chat_channel_label(channel)
      prefix = channel.private_channel? ? "🔒" : "#"
      "#{prefix} #{channel.name}"
    end

    def chat_workspace_name
      chat_workspace.name
    end
  end
end
