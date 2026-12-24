# frozen_string_literal: true

MessageBoard::Engine.routes.draw do
  root "channels#index"

  resources :channels, only: %i[index show new create] do
    resource :membership, only: %i[create destroy], controller: "channel_memberships"
    resources :members, only: %i[index create update destroy], controller: "channel_members"
    resources :messages, only: %i[create]
  end
end
