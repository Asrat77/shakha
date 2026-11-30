# frozen_string_literal: true

require_relative "../test_helper"

module Shakha
  class SlidingExpirationTest < ActionDispatch::IntegrationTest
    setup { Shakha.config.session_sliding_expiration = true }
    teardown { Shakha.config.session_sliding_expiration = false }

    test "is off by default" do
      assert_equal false, Config.new.session_sliding_expiration
    end

    test "expiry is measured from last use" do
      session_record = create_session_record
      session_record.update_columns(created_at: (Shakha.config.session_lifetime + 1.day).ago,
                                    updated_at: 1.hour.ago)

      assert_includes Shakha::Session.active, session_record
      refute session_record.expired?
      assert_in_delta (session_record.updated_at + Shakha.config.session_lifetime).to_f,
                      session_record.expires_at.to_f, 1.0
    end

    test "an idle session still expires" do
      session_record = create_session_record
      session_record.update_columns(updated_at: (Shakha.config.session_lifetime + 1.second).ago)

      refute_includes Shakha::Session.active, session_record
      assert session_record.expired?
    end

    test "an authenticated bearer request extends the session" do
      session_record = create_session_record
      session_record.update_columns(updated_at: 10.days.ago)

      get "/protected", headers: { "Authorization" => "Bearer #{session_record.token}" }
      assert_response :success
      assert_in_delta Time.current.to_f, session_record.reload.updated_at.to_f, 5.0
    end

    test "requests within the touch interval do not write" do
      session_record = create_session_record
      last_used = 10.seconds.ago
      session_record.update_columns(updated_at: last_used)

      get "/protected", headers: { "Authorization" => "Bearer #{session_record.token}" }
      assert_response :success
      assert_in_delta last_used.to_f, session_record.reload.updated_at.to_f, 0.001
    end

    test "a cookie session gets its cookie expiry refreshed" do
      session_record = create_session_record
      session_record.update_columns(updated_at: 10.days.ago)
      cookies[:shakha_session_token] = encrypted_cookie(session_record.token)

      get "/protected", headers: { "Accept" => "application/json" }
      assert_response :success
      set_cookie = Array(response.headers["Set-Cookie"]).join("\n")
      assert_match(/shakha_session_token=/, set_cookie)
      assert_match(/expires=/i, set_cookie)
    end

    test "fixed expiry ignores use when sliding is off" do
      Shakha.config.session_sliding_expiration = false
      session_record = create_session_record
      session_record.update_columns(updated_at: 10.days.ago)

      get "/protected", headers: { "Authorization" => "Bearer #{session_record.token}" }
      assert_response :success
      assert_operator session_record.reload.updated_at, :<, 9.days.ago
    end

    private

    def encrypted_cookie(value)
      jar = ActionDispatch::TestRequest.create(Rails.application.env_config).cookie_jar
      jar.encrypted[:shakha_session_token] = value
      jar[:shakha_session_token]
    end
  end
end
