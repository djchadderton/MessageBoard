# frozen_string_literal: true

require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_cable/engine"
require "turbo-rails"

module MessageBoard
  class Engine < ::Rails::Engine
    isolate_namespace MessageBoard

    config.generators do |generator|
      generator.test_framework :test_unit, fixture: false
      generator.helper false
      generator.assets false
      generator.javascript false
    end
  end
end
