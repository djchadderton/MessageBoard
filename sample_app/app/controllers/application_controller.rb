class ApplicationController < ActionController::Base
  before_action :require_login

  helper_method :current_user

  private

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = User.find_by(id: session[:user_id])
  end

  def require_login
    return if current_user

    session[:return_to] = request.fullpath if request.get?
    redirect_to host_login_path, alert: "Sign in to continue."
  end

  # Host paths are built explicitly because this controller is also the parent
  # of the mounted engine's controllers, where the host route helpers are not
  # automatically available.
  def host_login_path
    Rails.application.routes.url_helpers.login_path
  end

  def host_chat_path
    Rails.application.routes.url_helpers.message_board_path
  end
end
