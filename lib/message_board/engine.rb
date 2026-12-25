# frozen_string_literal: true

require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_cable/engine"
require "turbo-rails"
require "importmap-rails"
require "stimulus-rails"

module MessageBoard
  class Engine < ::Rails::Engine
    isolate_namespace MessageBoard

    initializer "message_board.importmap", before: "importmap" do |app|
      app.config.importmap.paths << root.join("config/importmap.rb")
      app.config.importmap.cache_sweepers << root.join("app/assets/javascripts")
    end

    config.generators do |generator|
      generator.test_framework :test_unit, fixture: false
      generator.helper false
      generator.assets false
      generator.javascript false
    end
  end
end
