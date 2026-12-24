Rails.application.routes.draw do
  mount MessageBoard::Engine => "/chat", as: :message_board
  root "sessions#new"

  get "login", to: "sessions#new", as: :login
  post "login", to: "sessions#create"
  delete "logout", to: "sessions#destroy", as: :logout

  # Health check used by Rails and uptime monitors.
  get "up" => "rails/health#show", as: :rails_health_check
end
