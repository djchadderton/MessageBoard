# frozen_string_literal: true

module MessageBoard
  class ApplicationRecord < ActiveRecord::Base
    self.abstract_class = true
  end
end
