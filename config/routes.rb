Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # The release this build was made from, for the preview's deploy check (ADR-0009 §7).
  get "release" => "releases#show"

  # The launcher's one-time code opens the owner's session (spec/01 §8); the app icon opens it, so it answers a GET.
  get "session/new" => "sessions#create", as: :new_session

  # Development and test only: signs the demo owner in for live evidence, and the styleguide (ui-style.md). Production
  # has no such route (test/static/dev_routes_test.rb).
  if Rails.env.local?
    get "dev/session" => "dev/sessions#create", as: :dev_session
    resource :styleguide, only: :show
  end

  root "home#show"

  # The activity drawer's entries (E-10), which the drawer loads when it opens.
  resource :activity, only: :show, path: "atividade"

  resources :command_probes, only: %i[ index create ]
  match "/mcp", to: BrainMcp::Endpoint, via: :all

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
end
