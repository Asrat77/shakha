ENV["RAILS_ENV"] ||= "test"
ENV["GOOGLE_CLIENT_ID"] ||= "test"
ENV["GOOGLE_CLIENT_SECRET"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "shakha/test_helpers"

class ActionDispatch::IntegrationTest
  include Shakha::TestHelpers
end
