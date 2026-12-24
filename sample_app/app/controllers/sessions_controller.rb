class SessionsController < ApplicationController
  skip_before_action :require_login, only: %i[new create]

  def new
    redirect_to host_chat_path if current_user
  end

  def create
    user = User.find_by(username: params[:username].to_s.strip.downcase)

    if user&.authenticate(params[:password].to_s)
      return_to = session.delete(:return_to)
      reset_session
      session[:user_id] = user.id
      redirect_to return_to.presence || host_chat_path, notice: "Welcome back, #{user.name}.", status: :see_other
    else
      flash.now[:alert] = "That username and password combination did not work."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    reset_session
    redirect_to host_login_path, notice: "You have been signed out.", status: :see_other
  end
end
