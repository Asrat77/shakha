# frozen_string_literal: true

Shakha.setup do |config|
  config.app_origin = ENV.fetch("APP_ORIGIN", "http://localhost:3000")
  config.app_name = "Shakha monolith example"

  config.google_client_id     = ENV["GOOGLE_CLIENT_ID"]
  config.google_client_secret = ENV["GOOGLE_CLIENT_SECRET"]

  config.providers = [ :google ]
end
