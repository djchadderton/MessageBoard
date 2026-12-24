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

    def chat_message_body(body)
      escaped = ERB::Util.html_escape(body.to_s).to_s
      highlighted = escaped.gsub(MessageBoard::MentionResolver::TOKEN_PATTERN) do |match|
        handle = Regexp.last_match(1)
        css = "mb-mention"
        css += " mb-mention--channel" if handle.casecmp?(MessageBoard::MentionResolver::CHANNEL_HANDLE)
        %(<span class="#{css}">#{match}</span>)
      end

      simple_format(highlighted, {}, sanitize: false)
    end
  end
end
