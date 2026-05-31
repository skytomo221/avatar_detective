module Admin
  class BaseController < ApplicationController
    layout "admin"

    before_action :require_login
    before_action :require_model_or_administrator
  end
end
