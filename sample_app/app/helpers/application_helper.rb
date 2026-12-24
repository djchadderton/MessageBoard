module ApplicationHelper
  # This sample layout is also rendered inside the mounted engine, where the
  # host app's route helpers are not mixed in. Build host paths explicitly so
  # the layout works from both host and engine controllers.
  def chat_home_path
    Rails.application.routes.url_helpers.message_board_path
  end

  def host_login_path
    Rails.application.routes.url_helpers.login_path
  end

  def host_logout_path
    Rails.application.routes.url_helpers.logout_path
  end
end
