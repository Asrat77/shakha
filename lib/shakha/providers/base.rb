# frozen_string_literal: true

module Shakha
  module Providers
    # The contract every OAuth provider implements. Subclass it and register
    # the subclass with {Shakha::Providers.register}; see docs/providers.md.
    class Base
      # @param state [String] opaque CSRF value; send it as the state param.
      # @param code_challenge [String] PKCE S256 challenge.
      # @param redirect_uri [String] Shakha's callback URL for this provider.
      # @param nonce [String, nil] OIDC nonce; send it if the provider
      #   supports it.
      # @return [String] the provider's authorization URL.
      def authorize_url(state:, code_challenge:, redirect_uri:, nonce: nil)
        raise NotImplementedError
      end

      # Swaps the authorization code for tokens at the provider.
      #
      # @param code [String] the code from the callback.
      # @param code_verifier [String] PKCE verifier.
      # @param redirect_uri [String] same value passed to {#authorize_url}.
      # @return [Hash] the token response, passed to {#identity_from_response}.
      # @raise [Shakha::OAuthError] when the provider rejects the code.
      def exchange_code(code:, code_verifier:, redirect_uri:)
        raise NotImplementedError
      end

      # @param token_response [Hash] what {#exchange_code} returned.
      # @param expected_nonce [String, nil] verify it against the ID token
      #   if the provider issues one.
      # @return [Hash] +:uid+ (String, required), +:email+, +:name+,
      #   +:picture+.
      # @raise [Shakha::OAuthError] when the identity can't be trusted.
      def identity_from_response(token_response, expected_nonce: nil)
        raise NotImplementedError
      end

      # @return [Symbol] the name the provider is registered under.
      def provider_name
        raise NotImplementedError
      end

      # @return [Array<String>] OAuth scopes to request.
      def scopes
        []
      end
    end
  end
end
