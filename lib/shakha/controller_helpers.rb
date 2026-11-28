# frozen_string_literal: true

require "active_support/concern"

module Shakha
  module ControllerHelpers
    extend ActiveSupport::Concern

    included do
      helper_method :current_session, :current_user, :signed_in? if respond_to?(:helper_method)
    end

    private

    def current_session
      return @current_session if defined?(@current_session)
      @current_session = find_session_from_cookie || find_session_from_bearer
    end

    def current_user
      current_session&.user
    end

    def signed_in?
      current_session.present?
    end

    def authenticate!
      return if signed_in?

      if shakha_browser_navigation?
        redirect_to shakha_sign_in_path(return_to: request.fullpath)
      else
        render json: { error: "Authentication required" }, status: :unauthorized
      end
    end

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
      Shakha::Session.active.find_by(token: token)
    end

    def find_session_from_bearer
      header = request.headers["Authorization"]
      return unless header&.start_with?("Bearer ")

      token = header.delete_prefix("Bearer ")
      Shakha::Session.active.find_by(token: token)
    end
  end
end
