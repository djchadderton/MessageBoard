# frozen_string_literal: true

MessageBoard::Engine.routes.draw do
  root "channels#index"

  resources :channels, only: %i[index show new create] do
    resource :membership, only: %i[create destroy], controller: "channel_memberships" do
      post :read, on: :member
    end
    resources :members, only: %i[index create destroy], controller: "channel_members"
    resources :mention_suggestions, only: :index
    resources :messages, only: %i[create]
  end
end
