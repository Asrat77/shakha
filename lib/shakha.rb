# frozen_string_literal: true

require "active_support"
require "active_support/deprecation"
require "shakha/version"
require "shakha/config"
require "shakha/config_validator"
require "shakha/pkce"
require "shakha/rate_limiter"
require "shakha/error_handler"
require "shakha/controller_helpers"
require "shakha/providers"
require "shakha/engine"

module Shakha
  class << self
    def setup
      yield(config)
    end

    def config
      @config ||= Config.new
    end

    # Deprecations warn here for at least one minor release before removal in
    # the next major. Registered with Rails.application.deprecators[:shakha].
    def deprecator
      @deprecator ||= ActiveSupport::Deprecation.new("2.0", "Shakha")
    end
  end

  class ConfigurationError < StandardError; end
  class PKCEError < StandardError; end
  class OAuthError < StandardError; end
  class ProviderNotFound < StandardError; end
end
