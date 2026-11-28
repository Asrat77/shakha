# frozen_string_literal: true

module Shakha
  class Engine < ::Rails::Engine
    isolate_namespace Shakha

    initializer "shakha.deprecator" do |app|
      app.deprecators[:shakha] = Shakha.deprecator if app.respond_to?(:deprecators)
    end

    config.after_initialize do
      Shakha::ConfigValidator.validate!(Shakha.config)
    end

    routes do
      root to: "auth#new"

      # Static routes MUST come before dynamic :provider routes
      get  "session"          => "session#show"
      get  "session/check"    => "session#check"
      post "session/exchange" => "session#exchange"
      get    "sessions"       => "sessions#index",   defaults: { format: :json }
      delete "sessions/:id"   => "sessions#destroy", defaults: { format: :json }, as: :revoke_session
      delete "sign_out"       => "auth#destroy"
      get "error"             => "auth#error"

      # Dynamic provider routes
      get ":provider"          => "auth#authorize", as: :authorize
      get ":provider/callback" => "auth#callback",  as: :callback
    end
  end
end
