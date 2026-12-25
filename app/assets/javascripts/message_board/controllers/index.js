import ComposerController from "message_board/controllers/composer_controller"
import MentionController from "message_board/controllers/mention_controller"

export function registerMessageBoardControllers(application) {
  application.register("message-board--composer", ComposerController)
  application.register("message-board--mention", MentionController)
}

export { ComposerController, MentionController }
