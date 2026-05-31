class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_locale

  helper_method :current_user, :logged_in?

  private

  def current_user
    @current_user ||= User.find_by(id: session[:user_id]) if session[:user_id]
  end

  def logged_in?
    current_user.present?
  end

  def require_login
    return if current_user

    redirect_to admin_login_path, alert: t("admin.sessions.login_required")
  end

  def require_model_or_administrator
    return if current_user&.model? || current_user&.administrator?

    redirect_to admin_login_path, alert: t("admin.sessions.login_required")
  end

  def require_administrator
    return if current_user&.administrator?

    redirect_to admin_dashboard_path, alert: t("admin.sessions.forbidden")
  end

  def set_locale
    locale = requested_locale
    I18n.locale = locale
    cookies[:locale] = locale if params[:locale].present?
  end

  def requested_locale
    [
      params[:locale],
      cookies[:locale],
      request.env["HTTP_ACCEPT_LANGUAGE"].to_s.scan(/^[a-z]{2}/).first,
      I18n.default_locale
    ].find { |locale| I18n.available_locales.map(&:to_s).include?(locale.to_s) } || I18n.default_locale
  end
end
