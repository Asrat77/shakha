# frozen_string_literal: true

require "active_support/concern"

module Shakha
  # Session lookup and an authentication filter for host-app controllers.
  #
  #   class ApplicationController < ActionController::Base
  #     include Shakha::ControllerHelpers
  #     before_action :authenticate!
  #   end
  #
  # The session comes from the encrypted shakha_session_token cookie or an
  # Authorization: Bearer header. current_session, current_user, and
  # signed_in? are also view helpers.
  module ControllerHelpers
    extend ActiveSupport::Concern

    included do
      helper_method :current_session, :current_user, :signed_in? if respond_to?(:helper_method)
    end

    private

    # @return [Shakha::Session, nil] the active session for this request,
    #   memoized.
    def current_session
      return @current_session if defined?(@current_session)
      @current_session = find_session_from_cookie || find_session_from_bearer
    end

    # @return [Shakha::User, nil]
    def current_user
      current_session&.user
    end

    # @return [Boolean]
    def signed_in?
      current_session.present?
    end

    # Before-action filter. Does nothing when signed in. Otherwise redirects
    # a browser page load to the sign-in page (coming back to this URL
    # afterwards) and answers everything else, including fetch() and XHR,
    # with 401 {"error":"Authentication required"}.
    #
    # @return [void]
    def authenticate!
      return if signed_in?

      if shakha_browser_navigation?
        redirect_to shakha_sign_in_path(return_to: request.fullpath)
      else
        render json: { error: "Authentication required" }, status: :unauthorized
      end
    end

    # Everything below is @api private.

    # Only a real page load in a browser should be redirected to sign in.
    # fetch() sends Accept: */* and curl sends nothing; both get a 401.
    def shakha_browser_navigation?
      return false if Rails.application.config.api_only
      return false if defined?(ActionController::API) && is_a?(ActionController::API)
      return false if request.xhr? || request.format.json?

      request.headers["Accept"].to_s.include?("text/html")
    end

    def shakha_sign_in_path(params)
      if respond_to?(:shakha) && shakha.respond_to?(:root_path)
        shakha.root_path(params)
      else
        "/auth/shakha?#{params.to_query}"
      end
    end

    def find_session_from_cookie
      return unless respond_to?(:cookies, true)
      token = cookies.encrypted[:shakha_session_token]
      return unless token

      session_record = Shakha::Session.active.find_by(token: token)
      shakha_write_session_cookie(session_record) if session_record&.slide_expiration!
      session_record
    end

    def find_session_from_bearer
      header = request.headers["Authorization"]
      return unless header&.start_with?("Bearer ")

      token = header.delete_prefix("Bearer ")
      session_record = Shakha::Session.active.find_by(token: token)
      session_record&.slide_expiration!
      session_record
    end

    def shakha_write_session_cookie(session_record)
      cookies.encrypted[:shakha_session_token] = {
        value: session_record.token,
        httponly: true,
        secure: Rails.env.production?,
        same_site: :lax,
        expires: session_record.expires_at
      }
    end
  end
end
