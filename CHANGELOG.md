# Changelog

All notable changes to this project are documented in this file.

## [Unreleased]

## [0.1.1] - 2026-12-25

### Changed

- Updated gemspec author, contact email, and homepage metadata.

## [0.1.0] - 2026-12-25

Initial release.

### Added

- Mountable `MessageBoard` Rails engine that uses the host application's existing users and authentication through `MessageBoard.configure` callables; host user IDs are stored as strings.
- Workspace-scoped channels, including public channel discovery and joining, private channels, archived read-only channels, and global admin channel membership management.
- A default public `#general` channel created for each new workspace, with automatic subscription for signed-in users and support for leaving and rejoining.
- Message timelines with posting, HTML-safe rendering, deleted-host-user handling, and the latest 50 root messages.
- Mention tagging with `@handle` and `@channel`, mention resolution from channel members and the tenant-scoped host directory, `@` autocomplete, mention highlighting, and "Tagged you" indicators.
- Per-channel and overall unread and unread-tagged counts, unread-message dividers, scroll-to-read behavior, and the `MessageBoard.unread_counts_for` host API.
- Real-time message updates over Turbo Streams and Action Cable with authorized, signed channel subscriptions.
- Stimulus controllers for mention autocomplete, keyboard message submission, real-time mention highlighting, and timeline scroll/read tracking, wired through `importmap-rails`.
- Standalone engine layout plus host-layout and host-Stimulus integration support.
- Installer generator that creates the initializer, copies migrations, and mounts the engine.
- Sample Rails host application and an automated test suite covering models, integration flows, Action Cable authorization, and the installer.

[0.1.1]: https://github.com/djchadderton/MessageBoard/releases/tag/v0.1.1
[0.1.0]: https://github.com/djchadderton/MessageBoard/releases/tag/v0.1.0
