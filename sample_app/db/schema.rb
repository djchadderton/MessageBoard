# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_24_133832) do
  create_table "message_board_channel_memberships", force: :cascade do |t|
    t.integer "channel_id", null: false
    t.string "user_id", null: false
    t.string "role", default: "member", null: false
    t.bigint "last_read_message_id"
    t.datetime "hidden_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel_id", "user_id"], name: "index_mb_memberships_on_channel_and_user", unique: true
    t.index ["channel_id"], name: "index_mb_memberships_on_channel_id"
    t.index ["user_id"], name: "index_mb_memberships_on_user_id"
  end

  create_table "message_board_channels", force: :cascade do |t|
    t.integer "workspace_id", null: false
    t.string "kind", default: "public", null: false
    t.string "name"
    t.string "topic"
    t.string "created_by_id", null: false
    t.datetime "archived_at"
    t.string "dm_key"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["workspace_id", "dm_key"], name: "index_mb_channels_on_workspace_and_dm_key", unique: true
    t.index ["workspace_id", "kind"], name: "index_mb_channels_on_workspace_and_kind"
    t.index ["workspace_id", "name"], name: "index_mb_channels_on_workspace_and_name", unique: true
    t.index ["workspace_id"], name: "index_mb_channels_on_workspace_id"
  end

  create_table "message_board_mentions", force: :cascade do |t|
    t.integer "message_id", null: false
    t.string "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id", "user_id"], name: "index_mb_mentions_on_message_and_user", unique: true
    t.index ["message_id"], name: "index_mb_mentions_on_message_id"
    t.index ["user_id"], name: "index_mb_mentions_on_user_id"
  end

  create_table "message_board_messages", force: :cascade do |t|
    t.integer "channel_id", null: false
    t.string "user_id", null: false
    t.bigint "parent_id"
    t.text "body", null: false
    t.string "client_token"
    t.datetime "edited_at"
    t.datetime "deleted_at"
    t.integer "replies_count", default: 0, null: false
    t.datetime "last_reply_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel_id", "client_token"], name: "index_mb_messages_on_channel_and_client_token", unique: true
    t.index ["channel_id", "parent_id", "id"], name: "index_mb_messages_timeline"
    t.index ["channel_id"], name: "index_mb_messages_on_channel_id"
    t.index ["parent_id"], name: "index_mb_messages_on_parent_id"
    t.index ["user_id"], name: "index_mb_messages_on_user_id"
  end

  create_table "message_board_reactions", force: :cascade do |t|
    t.integer "message_id", null: false
    t.string "user_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id", "user_id", "name"], name: "index_mb_reactions_on_message_user_and_name", unique: true
    t.index ["message_id"], name: "index_mb_reactions_on_message_id"
    t.index ["user_id"], name: "index_mb_reactions_on_user_id"
  end

  create_table "message_board_workspaces", force: :cascade do |t|
    t.string "host_key", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["host_key"], name: "index_mb_workspaces_on_host_key", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.string "username", null: false
    t.string "name", null: false
    t.string "password_digest", null: false
    t.boolean "admin", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  add_foreign_key "message_board_channel_memberships", "message_board_channels", column: "channel_id"
  add_foreign_key "message_board_channels", "message_board_workspaces", column: "workspace_id"
  add_foreign_key "message_board_mentions", "message_board_messages", column: "message_id"
  add_foreign_key "message_board_messages", "message_board_channels", column: "channel_id"
  add_foreign_key "message_board_reactions", "message_board_messages", column: "message_id"
end
