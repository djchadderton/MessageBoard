# frozen_string_literal: true

require_relative "lib/message_board/version"

Gem::Specification.new do |spec|
  spec.name = "message_board"
  spec.version = MessageBoard::VERSION
  spec.authors = ["MessageBoard contributors"]
  spec.email = ["maintainers@example.com"]

  spec.summary = "A Slack-like message board engine for Rails using the host app's accounts"
  spec.description = "A mountable Rails engine that adds channels, messages, threads, and direct messages " \
                     "to an existing application without duplicating its authentication or user model."
  spec.homepage = "https://example.com/message_board"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir["{app,config,db,lib}/**/*", "README.md", "CHANGELOG.md", "LICENSE.txt"].reject do |file|
      File.directory?(file) || file.end_with?(".keep")
    end
  end
  spec.require_paths = ["lib"]

  spec.add_dependency "rails", ">= 8.0", "< 9.0"
  spec.add_dependency "turbo-rails", ">= 2.0", "< 3.0"
  spec.add_dependency "importmap-rails", ">= 2.0", "< 3.0"
  spec.add_dependency "stimulus-rails", ">= 1.0", "< 2.0"
end
