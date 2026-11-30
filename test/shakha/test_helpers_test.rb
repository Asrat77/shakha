# frozen_string_literal: true

require_relative "../test_helper"
require "shakha/test_helpers"

module Shakha
  class TestHelpersTest < ActionDispatch::IntegrationTest
    include Shakha::TestHelpers

    test "shakha_sign_in creates a user and an active session" do
      session_record = shakha_sign_in(email: "a@example.com")
      assert_predicate session_record, :persisted?
      assert_equal "a@example.com", session_record.user.email
      assert_includes Shakha::Session.active, session_record
    end

    test "shakha_sign_in reuses a given user" do
      user = create_user
      assert_equal user, shakha_sign_in(user).user
    end

    test "shakha_auth_headers authenticates a request" do
      user = create_user
      get "/protected", headers: shakha_auth_headers(user)
      assert_response :success
      assert_equal user.email, JSON.parse(response.body)["email"]
    end

    test "shakha_complete_sign_in leaves a cookie session behind" do
      session_record = shakha_complete_sign_in(:github, uid: 42, email: "octo@example.com", return_to: "/home")
      assert_equal "octo@example.com", session_record.user.email
      assert_equal "github", session_record.user.provider
      assert_equal "42", session_record.user.uid
      assert_equal "/home", URI.parse(response.redirect_url).path

      get "/protected", headers: { "Accept" => "text/html" }
      assert_response :success
    end

    test "a stubbed provider is restored after the block" do
      shakha_stub_provider(:google) do
        refute_equal Shakha::Providers::Google, Shakha::Providers.resolve(:google).class
      end
      assert_equal Shakha::Providers::Google, Shakha::Providers.resolve(:google).class
    end

    test "a stubbed provider makes no network calls" do
      shakha_stub_provider(:google, email: "stub@example.com")
      get "/auth/shakha/google"
      callback = URI.parse(response.redirect_url)
      assert_equal "/auth/shakha/google/callback", callback.path

      get "#{callback.path}?#{callback.query}"
      assert_response :redirect
      assert_equal "stub@example.com", Shakha::User.last.email
    end
  end

  class TestHelpersRestoreTest < ActiveSupport::TestCase
    test "stubs from an earlier test do not leak" do
      assert_equal Shakha::Providers::Google, Shakha::Providers.resolve(:google).class
      assert_equal Shakha::Providers::GitHub, Shakha::Providers.resolve(:github).class
    end
  end
end
