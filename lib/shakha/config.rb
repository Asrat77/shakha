# frozen_string_literal: true

module Shakha
  # Settings for Shakha, set once at boot:
  #
  #   Shakha.setup do |config|
  #     config.app_origin = "https://app.example.com"
  #     config.providers = [ :google ]
  #   end
  #
  # Every option is part of the public API (see docs/public-api.md).
  class Config
    # @return [String] the Rails app's origin, e.g. "https://app.example.com".
    #   Used to build the OAuth redirect_uri. Required.
    attr_accessor :app_origin

    # @return [String] the name shown on the built-in sign-in page.
    #   Defaults to "Shakha".
    attr_accessor :app_name

    # @return [String, nil] Google OAuth client ID. Required when :google is
    #   in {#providers}.
    attr_accessor :google_client_id

    # @return [String, nil] Google OAuth client secret.
    attr_accessor :google_client_secret

    # @return [String, nil] GitHub OAuth client ID. Required when :github is
    #   in {#providers}.
    attr_accessor :github_client_id

    # @return [String, nil] GitHub OAuth client secret.
    attr_accessor :github_client_secret

    # @return [Array<Symbol>] enabled providers: built-in (:google, :github)
    #   or registered with {Shakha::Providers.register}. Defaults to [:google].
    attr_accessor :providers

    # @return [ActiveSupport::Duration] how long a session stays valid.
    #   Defaults to 30 days.
    attr_accessor :session_lifetime

    # @return [Boolean] when true, {#session_lifetime} counts from a session's
    #   last use instead of its creation. Defaults to false.
    attr_accessor :session_sliding_expiration

    # @return [Boolean] rate-limit the authorize and callback endpoints.
    #   Needs a cache store with atomic increments across processes.
    #   Defaults to false.
    attr_accessor :rate_limiting_enabled

    # @return [Array<String>, nil] origins besides {#app_origin} that
    #   return_to may point at, e.g. ["https://spa.example.com"].
    attr_accessor :allowed_redirect_origins

    # @return [Symbol] how the OAuth callback hands the session to the
    #   frontend: :exchange_code (default), a one-time code swapped via
    #   POST /session/exchange; or :token, deprecated, the token in the URL.
    attr_reader :redirect_token_delivery

    def initialize
      @app_name = "Shakha"
      @session_lifetime = 30.days
      @session_sliding_expiration = false
      @rate_limiting_enabled = false
      @providers = [ :google ]
      @redirect_token_delivery = :exchange_code
    end

    # @param value [Symbol] :exchange_code or :token
    # @deprecated :token is removed in Shakha 2.0.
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
