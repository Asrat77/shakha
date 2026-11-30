Rails.application.routes.draw do
  mount Shakha::Engine => "/auth/shakha"

  root "home#show"
  get "/dashboard", to: "dashboard#show"
end
