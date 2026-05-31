module Admin
  class SessionsController < ApplicationController
    layout "admin"

    rate_limit to: 10,
      within: 3.minutes,
      only: :create,
      with: -> { redirect_to admin_login_path, alert: t("errors.messages.too_many_requests") }

    def new
      redirect_to admin_dashboard_path if current_user
    end

    def create
      user = User.find_by(login_id: params[:login_id])

      if user&.active? && user.authenticate(params[:password])
        session[:user_id] = user.id
        redirect_to admin_dashboard_path, notice: t("admin.sessions.created")
      else
        flash.now[:alert] = t("admin.sessions.invalid")
        render :new, status: :unprocessable_entity
      end
    end

    def destroy
      reset_session
      redirect_to admin_login_path, notice: t("admin.sessions.destroyed")
    end
  end
end
