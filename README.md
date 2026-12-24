# MessageBoard

MessageBoard is a mountable, full-stack Ruby on Rails engine that adds a Slack-style team chat board to an existing Rails application. The host app keeps ownership of users, authentication, and tenancy. MessageBoard reads those accounts through a small set of configuration callables and never modifies the host `User` model or adds columns to its table.

This repository contains the engine and a runnable `sample_app/` host that mounts it at `/chat`.

## Requirements

- Ruby 3.2 or newer (the sample app was generated with Ruby 4.0.10)
- Rails 8.x (`>= 8.0`, `< 9.0`); the sample app uses Rails 8.1.4.1
- SQLite or PostgreSQL in the host app
- The host controller(s) already provide a signed-in user

## What is implemented

The current walkthrough scope covers the chat foundation:

- A workspace resolved lazily from a host-defined workspace key, with all engine data scoped to it
- A channel directory with your channels, public channel discovery, and unread badges
- Creating public and private channels; the creator joins as the first regular member
- Joining public channels (with a preview page for non-members) and leaving channels; any member can leave, and channels may have zero members because they do not require a channel admin
- Global channel administration through `admin_check`: global admins can search the configured `user_directory` to add people to any channel in their workspace and remove members from any channel
- Channel members can view the member list; no per-channel admin or role membership is stored
- A channel timeline showing the latest 50 root messages in chronological order, plus message posting
- Archived channels remain readable by members but are read-only and cannot be discovered or joined
- HTML-escaped message rendering and graceful handling of deleted host users ("Former member")
- Engine-owned tables prefixed `message_board_`
- A Rails installer that writes the initializer, copies migrations, and mounts the engine

The schema also includes tables and model validations for future direct-message channels, threads, reactions, and mentions, but those features do not have controllers or UI yet. There is no Action Cable realtime layer, search, file attachments, or notifications yet. The sample app has Turbo and Stimulus wired through importmap, but the engine forms work as ordinary HTTP requests and do not depend on JavaScript.

## Authentication and host boundary

MessageBoard does not ship login, signup, password reset, sessions, or a user model. Instead, `MessageBoard.configure` defines the boundary:

| Setting | Default | Purpose |
| --- | --- | --- |
| `parent_controller` | `"ActionController::Base"` | Host controller that `MessageBoard::ApplicationController` inherits. Set it to `"ApplicationController"` (the installer does) so host authentication callbacks run before chat code. |
| `layout` | `"message_board/application"` | Standalone engine layout. Set to your host layout name (for example `"application"`) to render chat inside it. |
| `user_class_name` | `"User"` | Host user model used only to batch-load display data. |
| `current_user` | `->(controller) { controller.send(:current_user) }` | Returns the signed-in host user for the current request. Returning `nil` denies access. |
| `workspace_key` | `->(_context) { "default" }` | Returns an opaque workspace/tenant key. The engine creates one `MessageBoard::Workspace` per key. |
| `workspace_name` | `->(_context) { "Team chat" }` | Display name for the workspace. |
| `display_name` | Inspects `full_name`, `name`, `display_name`, `username`, `login`, `email` | Name shown on messages and avatars. |
| `mention_handle` | Inspects `username`, `handle`, `login`, then falls back to `user-<id>` | Handle used for mentions. |
| `avatar_url` | `->(_user) { nil }` | Optional avatar URL. |
| `admin_check` | `->(_user) { false }` | Global admin flag. Global admins can manage channel membership for channels in their workspace, including private channels. It does not grant read/post access to private channel timelines unless the admin is also a channel member. |
| `user_directory` | `nil` | Optional lambda `->(query, current_user) { ... }` returning host users for pickers. It must be scoped to the current user's tenant/workspace. Required for adding channel members; without it the member page explains how to configure it. |

Host user IDs are stored as strings in the engine tables. Integer and UUID primary keys both work because the identifier is converted with `to_s`; nothing in the engine assumes the host table name or key type. Deleting a host user does not delete their messages, which continue to render as "Former member".

### Authorization model

- All engine endpoints require `MessageBoard::Host.current_user` to return a user. If the host `ApplicationController` already redirects unauthenticated requests, that redirect runs first; otherwise the engine responds with `401 Unauthorized`.
- Public channels are listed in discovery and can be joined by any signed-in member of the workspace.
- Private channels are visible only to their members, and global admin status does not bypass channel membership for reading or posting messages.
- Reading a channel timeline or posting a message requires an active channel membership. Viewing the member list requires channel membership or global admin status.
- Admins are global, resolved through `MessageBoard.config.admin_check`; there is no per-channel admin role. Only global admins can add or remove channel members. They can do so for any channel in their workspace, including private channels they have not joined.
- Members are added as regular members with existing history marked read. Channels do not require an admin member, and any member can leave even if they are the last member.
- Channels and memberships are always looked up through the workspace resolved from the host context, so another workspace's channels return `404`.

### Using the host layout

The default standalone layout needs no host layout integration. If you set `config.layout = "application"` to reuse the host layout, remember that the layout is rendered by an engine controller: host route helpers are not automatically available and `root_path` resolves against engine routes. The sample app's `sample_app/app/helpers/application_helper.rb` shows one approach: define small helpers that build host paths from `Rails.application.routes.url_helpers`, and include the engine stylesheet with:

```erb
<%= stylesheet_link_tag "message_board/application" %>
```

## Installing in a host app

Add the gem to the host Gemfile (use a path or git reference while developing):

```ruby
gem "message_board"
```

Then run the installer:

```bash
bundle install
bin/rails generate message_board:install chat
```

The generator:

1. Creates `config/initializers/message_board.rb` with commented configuration examples.
2. Copies the engine migrations into `db/migrate/` with fresh timestamps.
3. Mounts `MessageBoard::Engine` at the requested path (`/chat` in this example) with the route name `message_board`.
4. Skips files that already exist, so running it again is safe.

Options:

```bash
bin/rails generate message_board:install team-chat \
  --user-class=Accounts::User \
  --current-user-method=current_user!
```

- The mount path defaults to `chat`, and leading/trailing slashes are normalized.
- `--user-class` defaults to `User` and must be a valid Ruby constant path.
- `--current-user-method` defaults to `current_user` and must be a valid Ruby method name.

Invalid options stop the generator before any files are written. The installer only configures and mounts the engine; the host still owns the `current_user` method and the signed-in user session.

Next steps in the host app:

1. Review `config/initializers/message_board.rb` and set `workspace_key` (and `workspace_name`) to match your tenancy model, plus `display_name`, `mention_handle`, and `user_directory` as needed.
2. Run `bin/rails db:migrate`.
3. Visit the mount path while signed in through the host app.

For a multi-tenant host, the workspace resolver is called on every request (and is also written to work for Action Cable connections once realtime is added), so it can read the current account, subdomain, or membership. For example:

```ruby
config.workspace_key = ->(context) { Current.account&.id || "default" }
config.workspace_name = ->(_context) { Current.account&.name || "Team chat" }
```

## Sample host app

`sample_app/` is a small Rails 8.1 application with its own session login (`has_secure_password`/bcrypt), a `User` model with `username`, `name`, and `admin`, and the engine mounted at `/chat`. It also includes a host layout, sample CSS, and seeds for three demo accounts.

From the repository root:

```bash
cd sample_app
bundle install
bin/rails db:prepare
bin/rails db:seed
bin/rails server
```

Open <http://localhost:3000>. The seeded accounts are:

| Username | Password | Role |
| --- | --- | --- |
| `alice` | `password` | Global admin |
| `bob` | `password` | Member |
| `carol` | `password` | Member |

Sign in as different users in separate browser windows to try public channel discovery, private channel isolation, joining, unread badges, posting messages, and leaving channels. As the global admin `alice`, open `Members` from a channel header to search the host directory, add members, and remove members. `sample_app/config/initializers/message_board.rb` configures MessageBoard against the sample `User` model and workspace; the engine has no access to sample auth internals beyond the configured callables.

## Running the tests

The engine test suite is designed to boot the sample host app as its test environment, so the same code path is exercised from models through controllers, views, host auth, and the installer. From the repository root:

```bash
bundle install
bundle exec rake test
```

The suite covers:

- Configuration defaults and host resolver behavior, including UUID-style identifiers
- Workspace, channel, membership, message, reaction, and mention validations and scopes
- Integration flows: host login redirect, channel creation, public discovery and join, private channel denial, global admin member management, member listing and directory search, adding and removing members, leaving a channel with zero members, missing-directory and unknown-user handling, archived read-only channels, unread tracking, workspace isolation, and HTML/XSS escaping
- Installer generation, custom options, idempotence, invalid option handling, and migration copying

The sample app also has a smoke test that can be run independently:

```bash
cd sample_app
bin/rails test
```

The engine tests run from the root and use `sample_app`'s test database and copied migrations.

## Project layout

- `lib/message_board/` — configuration, host adapter, engine, version
- `lib/generators/message_board/install/` — installer and initializer template
- `app/models/message_board/` — ActiveRecord models for workspaces, channels, memberships, messages, reactions, and mentions
- `app/controllers/message_board/` — engine controllers and host adapter integration
- `app/views/message_board/` and `app/views/layouts/message_board/` — standalone UI
- `app/assets/stylesheets/message_board/` — namespaced engine styles
- `config/routes.rb` — engine routes
- `db/migrate/` — canonical engine migration
- `sample_app/` — runnable sample host application and its own test
- `test/` — engine model, host adapter, integration, and generator tests

## License

MIT. See [LICENSE.txt](LICENSE.txt).
