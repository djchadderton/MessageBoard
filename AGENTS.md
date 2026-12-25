# AGENTS.md

Guidance for coding agents working in this repository.

## Project overview

`message_board` is a mountable Ruby on Rails engine (`MessageBoard`) that adds Slack-style chat to an existing Rails host app while using the host app's existing user accounts and authentication. The repository also contains `sample_app/`, a runnable Rails 8.1 host that mounts the engine at `/chat` and is used by the engine test suite.

Core constraints:

- Do not create duplicate auth/user tables or add columns/models to the host `User`. Host user IDs are stored as strings in `message_board_*` tables.
- All engine tables, models, routes, views, CSS, and JS are namespaced under `MessageBoard` / `message_board` / `.mb-`.
- The engine owns no login UI. Host integration goes through `MessageBoard.configure` callables in `lib/message_board/configuration.rb` and `lib/message_board/host.rb`.
- Preserve progressive enhancement: forms work without JavaScript, and Stimulus/Turbo enhance them.

## Common commands

Run from the repository root unless noted.

```bash
# Engine test suite (boots sample_app as the test host)
bundle exec rake test

# Sample host test suite
cd sample_app && bin/rails test

# Herb view lint
herb lint app/views/message_board

# JavaScript syntax check
for f in app/assets/javascripts/message_board/application.js \
         app/assets/javascripts/message_board/controllers/*.js \
         sample_app/app/javascript/application.js; do node --check "$f" || exit 1; done

# Packaging / hygiene
gem build message_board.gemspec
git diff --check
```

Important: never run the root engine tests and the sample app tests concurrently. They share `sample_app/storage/test.sqlite3` and will lock or corrupt each other's test state. Run them sequentially.

The sample app may already have a development server on port 3000. Do not kill or reuse that process for ad-hoc verification. Use an alternate port and a temporary copy of the development database (`DATABASE_URL=sqlite3:/path/to/copy.sqlite3 bin/rails server -p 3112`) and clean up afterward.

## Architecture map

- `lib/message_board/configuration.rb` — host boundary settings (`current_user`, `cable_current_user`, `workspace_key`, `workspace_name`, `display_name`, `mention_handle`, `avatar_url`, `user_directory`, `admin_check`, `parent_controller`, `layout`).
- `lib/message_board/host.rb` — reads host users/tenancy only through configured callables.
- `lib/message_board.rb` — engine module and host API `MessageBoard.unread_counts_for(user, workspace_key:, context:)`.
- `app/models/message_board/workspace.rb` — tenant/workspace records. New workspaces get a public `general` channel; `subscribe_default_member!` auto-subscribes host users to `#general` until they leave (hidden membership).
- `app/models/message_board/channel.rb` — channel validations/scopes and membership helpers. `membership_for`/`member?` consider only visible (non-hidden) memberships.
- `app/models/message_board/channel_membership.rb` — read cursor (`last_read_message_id`), unread/tagged counts, `mark_read!`.
- `app/models/message_board/message.rb`, `mention.rb`, `mention_resolver.rb`, `reaction.rb`, `timeline_broadcaster.rb` — messaging, mention resolution, broadcasts.
- `app/controllers/message_board/application_controller.rb` — auth/workspace setup, auto default-channel subscription, sidebar loading.
- `app/controllers/message_board/channels_controller.rb` — channel directory and timeline rendering.
- `app/controllers/message_board/channel_memberships_controller.rb` — join/leave and `POST /channels/:channel_id/membership/read`.
- `app/controllers/message_board/channel_members_controller.rb` — admin membership management.
- `app/channels/message_board/timeline_channel.rb` — authorized Action Cable subscription for signed Turbo Stream names.
- `app/views/message_board/` — engine UI; `app/assets/stylesheets/message_board/application.css` uses `.mb-` classes.
- `app/assets/javascripts/message_board/controllers/` — Stimulus controllers (`composer`, `mention`, `timeline`) registered by `registerMessageBoardControllers` in `index.js`.
- `config/importmap.rb` and `lib/message_board/engine.rb` — engine importmap wiring. Host layouts using their own Stimulus app import `registerMessageBoardControllers`; the standalone layout loads `message_board/application`.
- `db/migrate/` — canonical engine migration. `sample_app/db/migrate` and `sample_app/db/schema.rb` mirror it for the test host; update them together when schema changes.
- `lib/generators/message_board/install/` — installer, copied migrations, initializer template.
- `README.md` — user-facing behavior, setup, host integration, and test coverage. Update it when behavior changes.

## Domain rules and behavior to preserve

- Workspaces are resolved lazily from a host-defined key and isolate all channels/messages/memberships.
- Public channels (`kind: "public"`) can be read and posted in by any signed-in user in the workspace without joining, but only members get unread/tagged notifications. Private channels require membership to read/post. Global admins (`admin_check`) manage channel membership but do not bypass private-channel read/post rules. Archived channels are read-only.
- Any member may leave a channel, including the last member; there are no per-channel admin roles.
- Every new workspace gets a public `#general` channel by default. Signed-in users are automatically subscribed on their first chat request (and via `unread_counts_for`). Leaving or being removed from `#general` hides the membership (`hidden_at`) so they are not automatically re-added; `#general` is then discoverable and can be rejoined.
- Mentions use `@<mention_handle>` (case-insensitive) and reserved `@channel`. The author is never self-tagged; unknown/duplicate handles are ignored. Direct handles resolve from channel members, then tenant-scoped `user_directory`; `@channel` fans out to current visible members.
- Unread state uses membership read cursors. Opening a channel does not mark it read. The timeline shows a red unread divider before the first unread message, scrolls to it (or the bottom if nothing is unread), and the timeline Stimulus controller posts to the read endpoint when the user reaches the bottom, replacing the sidebar via Turbo Stream. Posting a message advances the author's cursor.
- Real-time updates use channel-scoped signed Turbo Streams. `TimelineChannel` authorizes with `cable_current_user` + workspace and enforces public/private/archived/hidden rules. Broadcasts append `article[data-mb-message]` to `#message-list` and remove `#message-list-empty`; client-side mention highlighting is applied by the `mention` Stimulus controller.
- Non-GET redirects use `303 See Other` (`status: :see_other`).

## Coding conventions and gotchas

- Keep `# frozen_string_literal: true` at the top of Ruby files.
- Follow surrounding Rails style: thin controllers/models, named scopes, `MessageBoard::` namespace, string user IDs normalized with `to_s`.
- Views are linted with Herb. Never reference instance variables (`@foo`) inside partials; pass values explicitly as locals. The sidebar partial requires `channel:` (active channel or `nil`), including renders from views and Turbo Stream responses.
- Keep CSS scoped under `.mb-` and watch specificity: `.mb-shell a` has specificity (0,1,1), so sidebar-specific link colors need at least a matching/higher selector (e.g. `.mb-sidebar .mb-sidebar__heading-link`).
- Stimulus controllers live in `app/assets/javascripts/message_board/controllers/` and must be registered in both `index.js` exports/`registerMessageBoardControllers` and the engine entrypoint wiring. Avoid introducing build-tool dependencies; the engine uses importmap pins.
- Avoid JavaScript framework/build changes; plain Stimulus controllers are the established pattern.
- `sample_app/config/initializers/message_board.rb` configures the sample host against sample `User`; do not leak sample-only assumptions into engine code.
- Installed database tests use the sample app's test database. Root tests require `sample_app/config/environment` via `test/test_helper.rb`.
- Test helpers in `test/test_helper.rb`: `create_host_user`, `default_workspace`, `create_channel`, `add_member`, `sign_in_as`, `with_workspace_key`, `with_message_board_config`, `host_paths`, and engine `chat_paths` helpers in integration tests.
- When changing default-channel behavior, remember tests often assert global `MessageBoard::ChannelMembership.count`; warm up with a request after sign-in when testing "no membership created" paths because the first request auto-subscribes the user to `#general`.
- Keep `README.md` aligned with user-visible behavior and configuration.
