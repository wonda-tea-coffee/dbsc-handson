Rails.application.routes.draw do
  get "/up", to: "rails/health#show"

  post "/test", to: "test#index"

  post "/login", to: "sessions#create"
  get "/me", to: "sessions#show"
  post "/logout", to: "sessions#destroy"

  namespace :dbsc do
    post "/login", to: "sessions#create"
    post "/register", to: "registration#create"
    post "/refresh", to: "registration#refresh"
  end
end
