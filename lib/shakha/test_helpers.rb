# frozen_string_literal: true

module Shakha
  # Helpers for testing a host app that uses Shakha. Opt in with
  #
  #   require "shakha/test_helpers"
  #   class ActionDispatch::IntegrationTest
  #     include Shakha::TestHelpers
  #   end
  #
  # See docs/testing.md.
  module TestHelpers
    STUB_CODE = "shakha-test-code"

    # Creates a session (and a user, unless one is given) without going
    # through OAuth.
    #
    # @param user [Shakha::User, nil]
    # @param user_attributes [Hash] attributes for the new user.
    # @return [Shakha::Session]
    def shakha_sign_in(user = nil, **user_attributes)
      user ||= Shakha::User.create!(
        provider: "google",
        uid: SecureRandom.hex(8),
        email: "user-#{SecureRandom.hex(4)}@example.com",
        name: "Test User",
        **user_attributes
      )
      Shakha::Session.create!(user: user)
    end

    # Bearer headers for a session, or for a new session of a user.
    #
    # @param session_or_user [Shakha::Session, Shakha::User]
    # @return [Hash{String => String}]
    def shakha_auth_headers(session_or_user)
      session_record = session_or_user.is_a?(Shakha::Session) ? session_or_user : shakha_sign_in(session_or_user)
      { "Authorization" => "Bearer #{session_record.token}" }
    end

    # Replaces a provider so the OAuth round-trip runs without the network:
    # its authorize URL points straight back at Shakha's callback, and the
    # callback signs in a user with the given identity. Restored after the
    # block, or by shakha_restore_providers (called after each Minitest test).
    #
    # @param provider_name [Symbol]
    # @yield optionally, the code to run with the stub in place.
    # @return [void]
    def shakha_stub_provider(provider_name, uid: "test-uid", email: "user@example.com", name: "Test User", picture: nil)
      provider_name = provider_name.to_sym
      original = Shakha::Providers.resolve(provider_name).class
      identity = { provider: provider_name, uid: uid.to_s, email: email, name: name, picture: picture }

      stub = Class.new(original) do
        define_method(:authorize_url) do |state:, redirect_uri:, **|
          "#{redirect_uri}?#{{ code: STUB_CODE, state: state }.to_query}"
        end
        define_method(:exchange_code) { |**| {} }
        define_method(:identity_from_response) { |*, **| identity }
      end

      shakha_stubbed_providers[provider_name] ||= original
      Shakha::Providers.register(provider_name, stub)
      return unless block_given?

      begin
        yield
      ensure
        shakha_restore_providers
      end
    end

    # Puts back every provider stubbed by {#shakha_stub_provider}.
    #
    # @return [void]
    def shakha_restore_providers
      shakha_stubbed_providers.each { |name, klass| Shakha::Providers.register(name, klass) }
      shakha_stubbed_providers.clear
    end

    # Integration tests: runs authorize -> callback against a stubbed provider
    # so the session cookie is set, as a real browser sign-in would leave it.
    #
    # @param identity [Hash] passed to {#shakha_stub_provider}.
    # @return [Shakha::Session] the session the callback created.
    def shakha_complete_sign_in(provider_name = :google, mount_path: "/auth/shakha", return_to: nil, **identity)
      shakha_stub_provider(provider_name, **identity)
      query = return_to ? "?#{{ return_to: return_to }.to_query}" : ""
      get "#{mount_path}/#{provider_name}#{query}"
      callback = URI.parse(response.redirect_url)
      get "#{callback.path}?#{callback.query}"
      Shakha::Session.order(:id).last
    end

    # @api private
    def after_teardown
      shakha_restore_providers
      super
    end

    private

    def shakha_stubbed_providers
      @shakha_stubbed_providers ||= {}
    end
  end
end
