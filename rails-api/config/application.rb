require_relative "boot"
require "rails"
require "action_controller/railtie"
require "rails/test_unit/railtie"

Bundler.require(*Rails.groups)

module DbscLab
  class Application < Rails::Application
    config.load_defaults 8.1
    config.api_only = true
    config.middleware.use ActionDispatch::Cookies
    config.logger = ActiveSupport::Logger.new($stdout)
  end
end
