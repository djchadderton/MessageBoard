import "@hotwired/turbo-rails"
import { Application } from "@hotwired/stimulus"
import { registerMessageBoardControllers } from "message_board/controllers"

const application = Application.start()
application.debug = false
registerMessageBoardControllers(application)

export { application }
