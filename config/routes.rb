Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  root "cases#new"

  resources :cases, only: %i[new create show], param: :uuid do
    resources :abuse_reports, only: %i[new create]
  end

  scope module: :admin, as: :admin do
    get "login", to: "sessions#new", as: :login
    resource :session, only: %i[create destroy]

    get "dashboard", to: "dashboard#show", as: :dashboard

    resources :submissions, only: %i[index show] do
      member do
        patch :mark_inappropriate
        delete :purge_image
      end
    end

    resources :answer_slots, only: %i[update] do
      member do
        patch :mark_processing
        patch :mark_unknown
        patch :mark_skipped
        patch :requeue
      end
    end

    resources :answers, only: %i[create edit update destroy]

    resources :metadata_candidates, only: [] do
      member do
        post :adopt
        post :ignore
      end
    end

    resources :agreements, only: %i[create destroy]

    resources :users
    resources :answer_categories
    resources :activity_logs, only: %i[index show]
    resources :point_transactions, only: %i[index show create]
  end
end
