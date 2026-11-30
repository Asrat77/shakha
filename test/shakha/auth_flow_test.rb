# frozen_string_literal: true

require_relative "../test_helper"
require "jwt"

module Shakha
  class AuthFlowTest < ActionDispatch::IntegrationTest
    test "sign-in page renders a button per configured provider" do
      get "/auth/shakha"
      assert_response :success
      assert_select "a[href='/auth/shakha/google']"
      assert_select "a[href='/auth/shakha/github']"
    end

    test "authorize redirects to Google with PKCE params" do
      get "/auth/shakha/google"
      assert_response :redirect

      uri = URI.parse(response.redirect_url)
      params = URI.decode_www_form(uri.query).to_h

      assert_equal "accounts.google.com", uri.host
      assert_equal "test_client_id", params["client_id"]
      assert_equal "S256", params["code_challenge_method"]
      assert params["code_challenge"].present?
      assert params["state"].present?
      assert params["nonce"].present?
      assert_equal "http://localhost:3000/auth/shakha/google/callback", params["redirect_uri"]
    end

    test "full google flow: authorize, callback, exchange code, bearer session" do
      auth = start_google_authorize(return_to: "http://localhost:3000/done")
      stub_google_token(id_token: google_id_token(nonce: auth[:nonce]))

      get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      assert_response :redirect

      redirect = URI.parse(response.redirect_url)
      assert_equal "/done", redirect.path
      params = URI.decode_www_form(redirect.query).to_h
      code = params["code"]
      assert code.present?, "expected a one-time code in the redirect"
      assert_nil params["token"], "the session token must not appear in the URL"

      post "/auth/shakha/session/exchange", params: { code: code }
      assert_response :success
      token = JSON.parse(response.body)["token"]
      assert token.present?

      get "/auth/shakha/session", headers: { "Authorization" => "Bearer #{token}" }
      assert_response :success
      body = JSON.parse(response.body)
      assert_equal "user@example.com", body["user"]["email"]
      assert_equal "google", body["user"]["provider"]
    end

    test "monolith flow: the callback's session cookie authenticates later requests" do
      auth = start_google_authorize(return_to: "/dashboard")
      stub_google_token(id_token: google_id_token(nonce: auth[:nonce]))
      get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      assert_response :redirect

      get "/protected", headers: { "Accept" => "text/html" }
      assert_response :success
      assert_equal "user@example.com", JSON.parse(response.body)["email"]

      get "/auth/shakha/session"
      assert_response :success

      delete "/auth/shakha/sign_out", headers: { "Accept" => "application/json" }
      assert_response :success
      assert_equal 0, Shakha::Session.count

      get "/protected", headers: { "Accept" => "application/json" }
      assert_response :unauthorized
    end

    test "a returning user's profile fields are refreshed, no duplicate created" do
      create_user(provider: "google", uid: "google_123", email: "old@example.com")

      auth = start_google_authorize
      stub_google_token(id_token: google_id_token(nonce: auth[:nonce], email: "new@example.com"))

      assert_no_difference -> { Shakha::User.count } do
        get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      end
      assert_equal "new@example.com", Shakha::User.find_by(uid: "google_123").email
    end

    test "an exchange code is single-use" do
      code = complete_google_flow

      post "/auth/shakha/session/exchange", params: { code: code }
      assert_response :success

      post "/auth/shakha/session/exchange", params: { code: code }
      assert_response :unauthorized
    end

    test "an expired exchange code is rejected" do
      code = complete_google_flow
      Shakha::Session.last.update_columns(exchange_code_expires_at: 1.minute.ago)

      post "/auth/shakha/session/exchange", params: { code: code }
      assert_response :unauthorized
    end

    test "a blank exchange code is rejected" do
      post "/auth/shakha/session/exchange", params: { code: "" }
      assert_response :unauthorized
    end

    test "token delivery mode puts the token in the redirect URL" do
      assert_deprecated(/redirect_token_delivery = :token/, Shakha.deprecator) do
        Shakha.config.redirect_token_delivery = :token
      end
      auth = start_google_authorize(return_to: "http://localhost:3000/done")
      stub_google_token(id_token: google_id_token(nonce: auth[:nonce]))

      get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      params = URI.decode_www_form(URI.parse(response.redirect_url).query).to_h
      assert params["token"].present?
      assert_nil params["code"]
    ensure
      Shakha.config.redirect_token_delivery = :exchange_code
    end

    test "callback with mismatched state fails without creating a session" do
      start_google_authorize

      assert_no_difference -> { Shakha::Session.count } do
        get "/auth/shakha/google/callback", params: { code: "auth_code", state: "forged" }
      end
      assert_response :redirect
      assert_includes response.redirect_url, "error="
    end

    test "callback with a mismatched id_token nonce fails without creating a session" do
      auth = start_google_authorize
      stub_google_token(id_token: google_id_token(nonce: "wrong-nonce"))

      assert_no_difference -> { Shakha::Session.count } do
        get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      end
      assert_response :redirect
      assert_includes response.redirect_url, "error="
    end

    test "callback without a PKCE cookie fails" do
      assert_no_difference -> { Shakha::Session.count } do
        get "/auth/shakha/google/callback", params: { code: "auth_code", state: "whatever" }
      end
      assert_response :redirect
      assert_includes response.redirect_url, "error="
    end

    test "return_to on a foreign origin is rejected unless allowlisted" do
      get "/auth/shakha", params: { return_to: "https://evil.com/steal" }
      assert_response :success

      Shakha.config.allowed_redirect_origins = [ "https://myfrontend.com" ]
      auth = start_google_authorize(return_to: "https://myfrontend.com/login")
      stub_google_token(id_token: google_id_token(nonce: auth[:nonce]))

      get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      assert_response :redirect
      assert_equal "myfrontend.com", URI.parse(response.redirect_url).host
    end

    test "an unknown provider returns 404" do
      get "/auth/shakha/nonexistent"
      assert_response :not_found
      assert_equal "Unknown provider", JSON.parse(response.body)["error"]
    end

    test "a provider that is not enabled returns 404" do
      Shakha.config.providers = [ :google ]
      get "/auth/shakha/github"
      assert_response :not_found
    ensure
      Shakha.config.providers = [ :google, :github ]
    end

    test "session endpoints require auth" do
      get "/auth/shakha/session"
      assert_response :unauthorized

      get "/auth/shakha/session/check"
      assert_response :unauthorized
      assert_equal "expired", JSON.parse(response.body)["status"]
    end

    test "session check returns active for a valid bearer token" do
      session_record = create_session_record
      get "/auth/shakha/session/check",
          headers: { "Authorization" => "Bearer #{session_record.token}" }
      assert_response :success
      assert_equal "active", JSON.parse(response.body)["status"]
    end

    test "sign out destroys the session" do
      session_record = create_session_record

      delete "/auth/shakha/sign_out",
             headers: { "Authorization" => "Bearer #{session_record.token}", "Accept" => "application/json" }
      assert_response :success
      assert_nil Shakha::Session.find_by(id: session_record.id)

      get "/auth/shakha/session",
          headers: { "Authorization" => "Bearer #{session_record.token}" }
      assert_response :unauthorized
    end

    test "sign out redirects to a local return_to" do
      without_forgery_protection { delete "/auth/shakha/sign_out", params: { return_to: "/goodbye" } }
      assert_redirected_to "/goodbye"
    end

    test "sign out does not redirect to an untrusted host" do
      without_forgery_protection { delete "/auth/shakha/sign_out", params: { return_to: "https://evil.example/phish" } }
      assert_redirected_to "/"
    end

    test "sign out may redirect to an allowed origin" do
      Shakha.config.allowed_redirect_origins = [ "http://localhost:5173" ]
      without_forgery_protection { delete "/auth/shakha/sign_out", params: { return_to: "http://localhost:5173/bye" } }
      assert_redirected_to "http://localhost:5173/bye"
    end

    test "authenticate! in a host controller: 401 JSON, 302 HTML" do
      get "/protected", headers: { "Accept" => "application/json" }
      assert_response :unauthorized

      get "/protected"
      assert_response :redirect
      assert_includes response.redirect_url, "/auth/shakha"
    end

    test "authenticate! redirects a browser navigation to the mount point with return_to" do
      get "/protected?tab=1", headers: { "Accept" => "text/html,application/xhtml+xml,*/*;q=0.8" }
      assert_response :redirect
      assert_equal "http://www.example.com/auth/shakha/?return_to=%2Fprotected%3Ftab%3D1", response.redirect_url
    end

    test "authenticate! returns 401 to fetch's default Accept" do
      get "/protected", headers: { "Accept" => "*/*" }
      assert_response :unauthorized
      assert_equal "Authentication required", JSON.parse(response.body)["error"]
    end

    test "authenticate! returns 401 when no Accept header is sent" do
      get "/protected", headers: { "Accept" => "" }
      assert_response :unauthorized
    end

    test "authenticate! returns 401 to XHR even when it accepts HTML" do
      get "/protected", headers: { "Accept" => "text/html", "X-Requested-With" => "XMLHttpRequest" }
      assert_response :unauthorized
    end

    test "authenticate! in an ActionController::API controller always returns 401" do
      get "/protected_api", headers: { "Accept" => "text/html,application/xhtml+xml,*/*;q=0.8" }
      assert_response :unauthorized
      assert_equal "Authentication required", JSON.parse(response.body)["error"]
    end

    test "authenticate! passes with a valid bearer token" do
      session_record = create_session_record
      get "/protected", headers: { "Authorization" => "Bearer #{session_record.token}" }
      assert_response :success
      assert_equal session_record.user.email, JSON.parse(response.body)["email"]
    end

    test "expired session token is rejected" do
      session_record = create_session_record
      session_record.update_columns(created_at: (Shakha.config.session_lifetime + 1.day).ago)

      get "/protected", headers: { "Authorization" => "Bearer #{session_record.token}",
                                   "Accept" => "application/json" }
      assert_response :unauthorized
    end

    test "a successful callback emits shakha.sign_in" do
      events = capture_events("shakha.sign_in") { complete_google_flow }

      assert_equal 1, events.size
      payload = events.first
      assert_equal Shakha::User.find_by(uid: "google_123").id, payload[:user_id]
      assert_equal :google, payload[:provider]
      assert_equal "127.0.0.1", payload[:ip]
    end

    test "a failed callback emits shakha.auth_failure" do
      start_google_authorize
      events = capture_events("shakha.auth_failure") do
        get "/auth/shakha/google/callback", params: { code: "auth_code", state: "forged" }
      end

      assert_equal 1, events.size
      assert_equal :google, events.first[:provider]
      assert_equal "Shakha::PKCEError", events.first[:error]
    end

    test "sign out emits shakha.sign_out with the user id" do
      session_record = create_session_record
      events = capture_events("shakha.sign_out") do
        delete "/auth/shakha/sign_out",
               headers: { "Authorization" => "Bearer #{session_record.token}", "Accept" => "application/json" }
      end

      assert_equal [ { user_id: session_record.user_id } ], events
    end

    test "sign out without a session emits nothing" do
      events = capture_events("shakha.sign_out") do
        delete "/auth/shakha/sign_out", headers: { "Accept" => "application/json" }
      end

      assert_empty events
    end

    private

    # Runs authorize + callback and returns the one-time code from the redirect.
    def complete_google_flow(return_to: "http://localhost:3000/done")
      auth = start_google_authorize(return_to: return_to)
      stub_google_token(id_token: google_id_token(nonce: auth[:nonce]))
      get "/auth/shakha/google/callback", params: { code: "auth_code", state: auth[:state] }
      URI.decode_www_form(URI.parse(response.redirect_url).query).to_h["code"]
    end

    def capture_events(name)
      events = []
      callback = ->(*, payload) { events << payload }
      ActiveSupport::Notifications.subscribed(callback, name) { yield }
      events
    end

    def without_forgery_protection
      original = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = false
      yield
    ensure
      ActionController::Base.allow_forgery_protection = original
    end

    def start_google_authorize(return_to: nil)
      path = "/auth/shakha/google"
      path += "?return_to=#{CGI.escape(return_to)}" if return_to
      get path
      assert_response :redirect

      params = URI.decode_www_form(URI.parse(response.redirect_url).query).to_h
      { state: params["state"], nonce: params["nonce"] }
    end

    def stub_google_token(id_token:)
      stub_request(:post, "https://oauth2.googleapis.com/token")
        .to_return(
          status: 200,
          body: { access_token: "ya29.test", id_token: id_token,
                  token_type: "Bearer", expires_in: 3600 }.to_json,
          headers: { "Content-Type" => "application/json" }
        )
    end

    def google_id_token(nonce:, sub: "google_123", email: "user@example.com")
      JWT.encode({
        iss: "https://accounts.google.com",
        aud: "test_client_id",
        sub: sub,
        email: email,
        email_verified: true,
        name: "Test User",
        picture: "https://example.com/photo.jpg",
        nonce: nonce,
        iat: Time.now.to_i,
        exp: Time.now.to_i + 3600
      }, nil, "none")
    end
  end
end
