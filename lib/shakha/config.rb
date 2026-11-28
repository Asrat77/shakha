# frozen_string_literal: true

module Shakha
  class Config
    attr_accessor :app_origin,
                  :app_name,
                  :google_client_id,
                  :google_client_secret,
                  :github_client_id,
                  :github_client_secret,
                  :providers,
                  :session_lifetime,
                  :session_sliding_expiration,
                  :rate_limiting_enabled,
                  :allowed_redirect_origins

    attr_reader :redirect_token_delivery

    def initialize
      @app_name = "Shakha"
      @session_lifetime = 30.days
      @session_sliding_expiration = false
      @rate_limiting_enabled = false
      @providers = [ :google ]
      @redirect_token_delivery = :exchange_code
    end

    def redirect_token_delivery=(value)
      if value&.to_sym == :token
        Shakha.deprecator.warn(
          "config.redirect_token_delivery = :token puts the session token in the " \
          "redirect URL and will be removed in Shakha 2.0. Use the default " \
          ":exchange_code and POST the one-time code to /session/exchange instead."
        )
      end
      @redirect_token_delivery = value
    end
  end
end
