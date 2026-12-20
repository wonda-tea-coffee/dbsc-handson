ENV["RAILS_ENV"] = "test"
require_relative "../config/environment"
require "rspec/rails"

RSpec.configure do |config|
  config.order = :random
  config.before(:each, type: :request) do
    https!
    host! "localhost:9443"
    SessionsController::SESSIONS.clear
    Dbsc::SessionsController::SESSIONS.clear
  end
end
