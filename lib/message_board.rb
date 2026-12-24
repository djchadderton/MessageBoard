# frozen_string_literal: true

require "message_board/version"
require "message_board/configuration"
require "message_board/host"
require "message_board/engine"

module MessageBoard
  class NotAuthenticated < StandardError; end
  class ConfigurationError < StandardError; end

  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield config
    end

    # Useful in tests and for hosts that change identity configuration at runtime.
    def reset_configuration!
      @config = Configuration.new
    end
  end
end
