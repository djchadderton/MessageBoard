# frozen_string_literal: true

class CreateMessageBoardTables < ActiveRecord::Migration[8.0]
  def change
    create_table :message_board_workspaces do |t|
      t.string :host_key, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :message_board_workspaces, :host_key, unique: true, name: "index_mb_workspaces_on_host_key"

    create_table :message_board_channels do |t|
      t.references :workspace, null: false,
                   foreign_key: { to_table: :message_board_workspaces },
                   index: { name: "index_mb_channels_on_workspace_id" }
      t.string :kind, null: false, default: "public"
      t.string :name
      t.string :topic
      t.string :created_by_id, null: false
      t.datetime :archived_at
      t.string :dm_key
      t.timestamps
    end
    add_index :message_board_channels, [:workspace_id, :name], unique: true,
              name: "index_mb_channels_on_workspace_and_name"
    add_index :message_board_channels, [:workspace_id, :dm_key], unique: true,
              name: "index_mb_channels_on_workspace_and_dm_key"
    add_index :message_board_channels, [:workspace_id, :kind],
              name: "index_mb_channels_on_workspace_and_kind"

    create_table :message_board_channel_memberships do |t|
      t.references :channel, null: false,
                   foreign_key: { to_table: :message_board_channels },
                   index: { name: "index_mb_memberships_on_channel_id" }
      t.string :user_id, null: false
      t.string :role, null: false, default: "member"
      t.bigint :last_read_message_id
      t.datetime :hidden_at
      t.timestamps
    end
    add_index :message_board_channel_memberships, [:channel_id, :user_id], unique: true,
              name: "index_mb_memberships_on_channel_and_user"
    add_index :message_board_channel_memberships, :user_id,
              name: "index_mb_memberships_on_user_id"

    create_table :message_board_messages do |t|
      t.references :channel, null: false,
                   foreign_key: { to_table: :message_board_channels },
                   index: { name: "index_mb_messages_on_channel_id" }
      t.string :user_id, null: false
      t.bigint :parent_id
      t.text :body, null: false
      t.string :client_token
      t.datetime :edited_at
      t.datetime :deleted_at
      t.integer :replies_count, null: false, default: 0
      t.datetime :last_reply_at
      t.timestamps
    end
    add_index :message_board_messages, [:channel_id, :parent_id, :id],
              name: "index_mb_messages_timeline"
    add_index :message_board_messages, :parent_id, name: "index_mb_messages_on_parent_id"
    add_index :message_board_messages, [:channel_id, :client_token], unique: true,
              name: "index_mb_messages_on_channel_and_client_token"
    add_index :message_board_messages, :user_id, name: "index_mb_messages_on_user_id"

    create_table :message_board_reactions do |t|
      t.references :message, null: false,
                   foreign_key: { to_table: :message_board_messages },
                   index: { name: "index_mb_reactions_on_message_id" }
      t.string :user_id, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :message_board_reactions, [:message_id, :user_id, :name], unique: true,
              name: "index_mb_reactions_on_message_user_and_name"
    add_index :message_board_reactions, :user_id, name: "index_mb_reactions_on_user_id"

    create_table :message_board_mentions do |t|
      t.references :message, null: false,
                   foreign_key: { to_table: :message_board_messages },
                   index: { name: "index_mb_mentions_on_message_id" }
      t.string :user_id, null: false
      t.timestamps
    end
    add_index :message_board_mentions, [:message_id, :user_id], unique: true,
              name: "index_mb_mentions_on_message_and_user"
    add_index :message_board_mentions, :user_id, name: "index_mb_mentions_on_user_id"
  end
end
