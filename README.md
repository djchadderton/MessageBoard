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

- A workspace resolved lazily from a host-defined workspace key, with all engine data scoped to it; each new workspace starts with a public `#general` channel
- Signed-in users are automatically subscribed to `#general` the first time they use chat (or request unread counts), with the usual option to leave and rejoin through public channel discovery
- A channel directory with your channels, public channel discovery, and unread badges
- Creating public and private channels; the creator joins as the first regular member
- Public channels can be read and posted in by any signed-in user in the workspace without joining; joining adds a membership so the channel appears in the sidebar and unread badges/notifications start
- Leaving public channels; any member can leave, and channels may have zero members because they do not require a channel admin
- Global channel administration through `admin_check`: global admins can search the configured `user_directory` to add people to any channel in their workspace and remove members from any channel
- Channel members and public-channel viewers can see the member list; no per-channel admin or role membership is stored
- Tagging people in messages with `@handle` (matching the host `mention_handle`) or `@channel` to tag every current channel member, with mention highlighting and a "Tagged you" marker
- `@` mention autocomplete in the message composer, backed by current channel members and the tenant-scoped host directory, with keyboard navigation and suggestion insertion, implemented as a Stimulus controller over the ordinary HTTP form
- Pressing Enter or Shift-Enter in the message composer submits the message (while mention suggestions are open, Enter selects the active suggestion)
- Real-time mention highlighting is handled by a Stimulus controller on each message, including messages appended by Turbo Streams
- Unread channels show a red unread-messages divider at the first unread message; entering the channel scrolls to that divider (or to the bottom when nothing is unread), and scrolling to the bottom marks the channel read and refreshes the sidebar unread/tagged counts
- Per-channel unread message and unread tagged-message badges in the sidebar and channel cards, plus overall unread and tagged totals in the sidebar
- A host API, `MessageBoard.unread_counts_for(user)`, that returns overall unread and unread tagged message counts for a host user in a workspace
- Real-time timeline updates over Turbo Streams and Action Cable: new messages are appended to other viewers' open channel timelines, the empty-state placeholder is removed, and client-side highlighting marks messages that tag the current viewer
- A channel timeline showing the latest 50 root messages in chronological order, plus message posting
- Archived channels remain readable by members but are read-only and cannot be discovered or joined
- HTML-escaped message rendering and graceful handling of deleted host users ("Former member")
- Engine-owned tables prefixed `message_board_`
- A Rails installer that writes the initializer, copies migrations, and mounts the engine

The schema also includes tables and model validations for future direct-message channels, threads, and reactions; those features do not have controllers or UI yet. Mention rows are created and surfaced as tagged-message indicators, with `@` autocomplete in the composer, but there is no dedicated mentions inbox yet. There is no search or file attachments. Real-time timeline updates use Turbo Streams over Action Cable; forms still work as ordinary HTTP requests, with JavaScript progressively enhancing the composer (mention suggestions and keyboard submission) and highlighting messages appended by Turbo Streams. The sample app has Turbo and Stimulus wired through importmap, and the engine contributes its controller pins and modules through `importmap-rails`.

## Authentication and host boundary

MessageBoard does not ship login, signup, password reset, sessions, or a user model. Instead, `MessageBoard.configure` defines the boundary:

| Setting | Default | Purpose |
| --- | --- | --- |
| `parent_controller` | `"ActionController::Base"` | Host controller that `MessageBoard::ApplicationController` inherits. Set it to `"ApplicationController"` (the installer does) so host authentication callbacks run before chat code. |
| `layout` | `"message_board/application"` | Standalone engine layout. Set to your host layout name (for example `"application"`) to render chat inside it. |
| `user_class_name` | `"User"` | Host user model used only to batch-load display data. |
| `current_user` | `->(controller) { controller.send(:current_user) }` | Returns the signed-in host user for the current request. Returning `nil` denies access. |
| `cable_current_user` | `->(connection) { connection.send(:current_user) }` | Returns the signed-in host user for an Action Cable connection. Define `identified_by :current_user` in `ApplicationCable::Connection` (as the sample app does) or override this callable. Returning `nil` rejects real-time subscriptions. |
| `workspace_key` | `->(_context) { "default" }` | Returns an opaque workspace/tenant key. The engine creates one `MessageBoard::Workspace` per key. |
| `workspace_name` | `->(_context) { "Team chat" }` | Display name for the workspace. |
| `display_name` | Inspects `full_name`, `name`, `display_name`, `username`, `login`, `email` | Name shown on messages and avatars. |
| `mention_handle` | Inspects `username`, `handle`, `login`, then falls back to `user-<id>` | Handle used for `@handle` tags and mention links. Matching is case-insensitive. |
| `avatar_url` | `->(_user) { nil }` | Optional avatar URL. |
| `admin_check` | `->(_user) { false }` | Global admin flag. Global admins can manage channel membership for channels in their workspace, including private channels. It does not grant read/post access to private channel timelines unless the admin is also a channel member. |
| `user_directory` | `nil` | Optional lambda `->(query, current_user) { ... }` returning host users for pickers. It must be scoped to the current user's tenant/workspace. Required for adding channel members and for resolving `@handle` tags outside the channel's current membership; `@channel` and tags of current channel members work without it. Without it the member page explains how to configure it. |

Host user IDs are stored as strings in the engine tables. Integer and UUID primary keys both work because the identifier is converted with `to_s`; nothing in the engine assumes the host table name or key type. Deleting a host user does not delete their messages, which continue to render as "Former member".

### Authorization model

- All engine endpoints require `MessageBoard::Host.current_user` to return a user. If the host `ApplicationController` already redirects unauthenticated requests, that redirect runs first; otherwise the engine responds with `401 Unauthorized`.
- Every workspace has a public `#general` channel created automatically. When a signed-in user first uses chat in that workspace, the engine subscribes them to `#general` if they have not subscribed before. Leaving `#general` (or being removed from it) hides that membership so the user is not re-subscribed automatically, and `#general` appears in public channel discovery so they can rejoin.
- Public channels are listed in discovery and can be joined by any signed-in user in the workspace. Any signed-in user can also open an active public channel, view its timeline and member list, and post without joining.
- Joining a public channel creates a membership and marks existing history read. Only members receive unread badges/notifications, and only members appear in the channel's member list. Posting as a non-member does not create a membership.
- Private channels are visible only to their members, and global admin status does not bypass channel membership for reading or posting messages.
- Reading a private channel timeline or posting to a private channel requires an active channel membership. Viewing a private channel's member list requires membership or global admin status.
- Admins are global, resolved through `MessageBoard.config.admin_check`; there is no per-channel admin role. Only global admins can add or remove channel members. They can do so for any channel in their workspace, including private channels they have not joined.
- Members are added as regular members with existing history marked read. Channels do not require an admin member, and any member can leave even if they are the last member.
- Archived channels remain readable by members but are read-only. They are not discoverable, and non-members cannot open or post to them.
- Channels and memberships are always looked up through the workspace resolved from the host context, so another workspace's channels return `404`.
- Real-time timeline subscriptions enforce the same read rules as HTTP channel views: active public channels allow any signed-in user in the workspace, while private channels and archived public channels require a non-hidden membership. The signed Turbo Stream name is also verified before subscribing.

### Tagging and unread counts

- Mention syntax is `@handle` using the host's `mention_handle` (for example `@bob`), plus `@channel` to tag every current visible member of the channel. Matching is case-insensitive, and `channel` is reserved for the channel-wide tag.
- Mentioning yourself, duplicate handles, and unknown handles are ignored. Tags of current channel members resolve without a directory; other `@handle` tags resolve through the tenant-scoped `user_directory`.
- Typing `@` in the composer searches current channel members and, when present, the tenant-scoped `user_directory`; `@channel` is always offered first. Suggestions can be chosen with Arrow keys plus Enter/Tab or by clicking, and inserting a suggestion completes the `@handle` token in place.
- Each tagged message stores one mention row per tagged host user. `@channel` fans out to the channel's current members at post time, so members added later do not receive retroactive tags. Non-members of public channels do not receive unread or tagged notifications.
- Unread counts use each membership's read cursor. Opening a channel scrolls to a red "Unread messages" divider before the first unread message instead of marking everything read immediately. Scrolling to the bottom of that channel posts to the membership read endpoint, advances the cursor, and refreshes the sidebar badges and overall totals. Deleted messages are excluded, and the author's own messages do not count as unread.
- The sidebar and channel cards show an unread message badge and a separate `@` tagged badge per channel. The sidebar header also shows overall unread and tagged totals whenever anything is unread.
- Tagged messages are highlighted in the timeline, with mention spans styled in the message body and a "Tagged you" marker when the current user is tagged. This highlighting also applies to messages appended by real-time updates.
- The host can request a user's overall pending counts across their channels in a workspace:

```ruby
counts = MessageBoard.unread_counts_for(current_user)
# => { unread: 3, tagged: 1 }

# Explicit tenant key:
counts = MessageBoard.unread_counts_for(current_user, workspace_key: current_account.id)

# Or let the configured workspace_key callable resolve from a context object:
counts = MessageBoard.unread_counts_for(current_user, context: current_account)
```

`unread_counts_for` accepts a host user object or an ID string/integer and returns `{ unread:, tagged: }`, where `tagged` counts unread messages that mention the user directly or through `@channel`. It returns zeros for a workspace with no matching data. Calling it also ensures the user has the default `#general` subscription, so unread `#general` messages are included even before the user opens the chat UI.

### Using the host layout

The default standalone layout needs no host layout integration. It includes `action_cable_meta_tag`, the engine stylesheet, and `javascript_importmap_tags "message_board/application"`, which loads Turbo, Stimulus, and the engine controllers through `importmap-rails`. The engine contributes its own importmap pins automatically. If you set `config.layout = "application"` to reuse the host layout, remember that the layout is rendered by an engine controller: host route helpers are not automatically available and `root_path` resolves against engine routes. The sample app's `sample_app/app/helpers/application_helper.rb` shows one approach: define small helpers that build host paths from `Rails.application.routes.url_helpers`. The host layout must also include the Action Cable meta tag and load Turbo, Stimulus, and the engine's Stimulus controllers. With `importmap-rails`, include `javascript_importmap_tags` and register the engine controllers from the host JavaScript (as the sample app does):

```erb
<%= action_cable_meta_tag %>
<%= stylesheet_link_tag "message_board/application" %>
<%= javascript_importmap_tags %>
```

```js
// app/javascript/application.js
import "@hotwired/turbo-rails"
import "controllers"
import { application } from "controllers/application"
import { registerMessageBoardControllers } from "message_board/controllers"

registerMessageBoardControllers(application)
```

Alternatively, a host layout that does not need its own JavaScript entrypoint can load the engine entry point directly; it imports Turbo and starts a Stimulus application with the engine controllers:

```erb
<%= action_cable_meta_tag %>
<%= stylesheet_link_tag "message_board/application" %>
<%= javascript_importmap_tags "message_board/application" %>
```

Hosts using another bundler can import the same modules from `message_board/controllers` and load Turbo separately.

### Real-time updates

Channel timelines subscribe to Turbo Streams over Action Cable. When a message is created successfully, the engine broadcasts a stream that removes the empty-timeline placeholder if present and appends the rendered message to the channel's timeline. Other viewers see it appear without reloading. Validation failures and unauthorized posts do not broadcast.

The subscription channel, `MessageBoard::TimelineChannel`, verifies the signed Turbo Stream name and authorizes the Action Cable connection before subscribing. It follows the same rules as channel pages: a signed-in user can subscribe to an active public channel in the workspace, while private channels and archived public channels require membership. Hidden memberships do not grant access.

Host setup for real-time updates:

1. Ensure Action Cable is available at `/cable` and the layout includes `<%= action_cable_meta_tag %>`.
2. Authenticate Action Cable connections from the host session and expose the same host user object, either with `identified_by :current_user` in `ApplicationCable::Connection` (see the sample app) or by configuring `cable_current_user`.
3. Load Turbo, Stimulus, and the engine controllers in the host layout (for example with `javascript_importmap_tags` and `registerMessageBoardControllers` as shown above).
4. Configure the Action Cable adapter for your environment in `config/cable.yml` (the sample app uses `async` in development; production hosts should use a shared adapter such as Solid Cable or Redis).
5. Make sure `workspace_key` can resolve the workspace from an Action Cable connection as well as from a controller; the default lambda accepts either context.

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
2. Configure Action Cable authentication (`ApplicationCable::Connection`) and add `action_cable_meta_tag` and Turbo to the host layout for real-time updates.
3. Run `bin/rails db:migrate`.
4. Visit the mount path while signed in through the host app.

For a multi-tenant host, the workspace resolver is called on every request and for Action Cable connections, so it can read the current account, subdomain, or membership. For example:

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

Sign in as different users in separate browser windows to try the default `#general` channel, public channel discovery, reading and posting in public channels without joining, joining to follow unread badges, private channel isolation, typing `@` for mention autocomplete, sending with Enter or Shift-Enter, tagging with `@username` and `@channel`, unread/tagged indicators, and leaving channels. New messages also appear in real time in other viewers' open channel timelines without a refresh. As the global admin `alice`, open `Members` from a channel header to search the host directory, add members, and remove members. `sample_app/config/initializers/message_board.rb` configures MessageBoard against the sample `User` model and workspace; the engine has no access to sample auth internals beyond the configured callables. `sample_app/app/channels/application_cable/connection.rb` authenticates Action Cable connections from the host session.

## Running the tests

The engine test suite is designed to boot the sample host app as its test environment, so the same code path is exercised from models through controllers, views, host auth, and the installer. From the repository root:

```bash
bundle install
bundle exec rake test
```

The suite covers:

- Configuration defaults and host resolver behavior, including UUID-style identifiers
- Workspace, channel, membership, message, reaction, and mention validations and scopes; default `#general` creation and subscription behavior
- Integration flows: host login redirect, default `#general` subscription, leaving and rejoining `#general`, channel creation, public discovery and join, non-member reading/posting in public channels without notifications, private channel denial, global admin member management, member listing and directory search, adding and removing members, leaving a channel with zero members, missing-directory and unknown-user handling, archived read-only channels, unread tracking and scrolling divider boundaries, tagging with `@handle`/`@channel`, mention autocomplete authorization/search, composer wiring and keyboard submission, per-channel and overall unread/tagged indicators, host unread count API, workspace isolation, HTML/XSS escaping, Turbo Stream broadcasts and subscription markup
- Action Cable subscription authorization for public non-members, private members/non-members, archived channels, hidden memberships, cross-workspace channels, tampered stream names, and unauthenticated connections; host `ApplicationCable::Connection` session authentication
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
- `app/models/message_board/` — ActiveRecord models for workspaces, channels, memberships, messages, reactions, and mentions, plus the mention resolver and timeline broadcaster
- `app/controllers/message_board/` — engine controllers and host adapter integration
- `app/channels/message_board/` — authorized Action Cable subscription channel for timeline updates
- `app/views/message_board/` and `app/views/layouts/message_board/` — standalone UI
- `app/assets/stylesheets/message_board/` — namespaced engine styles
- `app/assets/javascripts/message_board/` — Stimulus controllers and entrypoint for mention autocomplete, keyboard send, real-time mention highlighting, and timeline scroll/unread tracking
- `config/importmap.rb` — engine importmap pins for Turbo, Stimulus, the entrypoint, and controllers
- `config/routes.rb` — engine routes
- `db/migrate/` — canonical engine migration
- `sample_app/` — runnable sample host application and its own test
- `test/` — engine model, host adapter, integration, and generator tests

## License

MIT. See [LICENSE.txt](LICENSE.txt).
