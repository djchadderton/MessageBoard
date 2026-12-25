import ComposerController from "message_board/controllers/composer_controller"
import MentionController from "message_board/controllers/mention_controller"
import TimelineController from "message_board/controllers/timeline_controller"

export function registerMessageBoardControllers(application) {
  application.register("message-board--composer", ComposerController)
  application.register("message-board--mention", MentionController)
  application.register("message-board--timeline", TimelineController)
}

export { ComposerController, MentionController, TimelineController }
