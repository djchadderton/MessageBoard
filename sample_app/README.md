# Sample host app for MessageBoard

This is a small Rails 8.1 application that mounts the MessageBoard engine from the repository root at `/chat`. It demonstrates using existing host accounts through the engine's configuration callables without changing the host `User` model.

## Setup

```bash
bundle install
bin/rails db:prepare
bin/rails db:seed
bin/rails server
```

Visit <http://localhost:3000>. The engine redirects unauthenticated visitors to `/login`. Seeded accounts (password `password` for all):

- `alice` — Alice Rivera, global admin
- `bob` — Bob Chen
- `carol` — Carol Williams

## Configuration

- `app/controllers/application_controller.rb` owns session authentication. `current_user` is the host boundary the engine calls.
- `app/models/user.rb` is the host account model (`username`, `name`, `admin`, `has_secure_password`).
- `config/initializers/message_board.rb` maps MessageBoard onto those accounts and sets the sample workspace.
- `app/channels/application_cable/connection.rb` authenticates Action Cable connections from the host session (`session[:user_id]`) and exposes `current_user`, which the engine uses for real-time timeline subscriptions.
- `config/cable.yml` uses the `async` adapter in development and the `test` adapter in tests; production expects Redis via `REDIS_URL`.
- `config/routes.rb` mounts `MessageBoard::Engine` at `/chat` and defines login/logout routes.
- `app/views/layouts/application.html.erb` renders the engine inside the sample host layout and includes the Action Cable meta tag, engine stylesheet, and `javascript_importmap_tags`. `app/javascript/application.js` imports Turbo and the host Stimulus application, then registers the engine controllers from `message_board/controllers`; the engine contributes its own importmap pins. `app/helpers/application_helper.rb` builds host paths explicitly because host route helpers are not automatically available inside the mounted engine.
- `db/migrate/20261224133832_create_message_board_tables.rb` was copied by `bin/rails generate message_board:install chat`.

To re-run the installer against this app (it skips existing files):

```bash
bin/rails generate message_board:install chat
```

## Tests

```bash
bin/rails test
```

The smoke test signs in as a global admin through the host session, creates a channel, posts and tags members through the `user_directory` picker and `@` mentions (with autocomplete backed by the host directory), checks the host unread/tagged count API, adds and removes a channel member, and signs out. Public channels can also be read and posted in by signed-in non-members, who only start receiving unread notifications after joining. Opening a channel with unread messages scrolls to a red unread divider, and scrolling to the bottom marks it read and refreshes the sidebar counts. New messages are broadcast over Turbo Streams to other viewers' open channel timelines; open two browser windows signed in as different users to see updates arrive without a refresh. The main engine test suite lives at the repository root and boots this sample app as its test host, including the Action Cable connection and timeline subscription tests.
