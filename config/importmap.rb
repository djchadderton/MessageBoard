# frozen_string_literal: true

pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "message_board/application", to: "message_board/application.js"
pin_all_from File.expand_path("../app/assets/javascripts/message_board/controllers", __dir__),
             under: "message_board/controllers"
