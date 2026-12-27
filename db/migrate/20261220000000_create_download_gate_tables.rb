# frozen_string_literal: true

class CreateDownloadGateTables < ActiveRecord::Migration[8.1]
  def change
    create_table :download_gate_resources, if_not_exists: true do |t|
      t.string :resource_key, null: false
      t.integer :topic_id
      t.string :title
      t.text :note
      t.string :status, null: false, default: "active"
      t.integer :created_by_id
      t.integer :updated_by_id
      t.timestamps
    end

    add_index :download_gate_resources, :resource_key, unique: true, if_not_exists: true
    add_index :download_gate_resources, :topic_id, if_not_exists: true
    add_index :download_gate_resources, :status, if_not_exists: true

    create_table :download_gate_mirrors, if_not_exists: true do |t|
      t.integer :resource_id, null: false
      t.string :provider, null: false
      t.string :label
      t.text :url_encrypted
      t.text :code_encrypted
      t.integer :position, null: false, default: 0
      t.datetime :expires_at
      t.string :status, null: false, default: "active"
      t.datetime :last_checked_at
      t.string :last_check_status
      t.timestamps
    end

    add_index :download_gate_mirrors, :resource_id, if_not_exists: true
    add_index :download_gate_mirrors, :status, if_not_exists: true
    add_index :download_gate_mirrors, :expires_at, if_not_exists: true

    create_table :download_gate_events, if_not_exists: true do |t|
      t.integer :resource_id
      t.integer :mirror_id
      t.integer :topic_id
      t.integer :user_id
      t.string :session_hash
      t.string :ip_hash
      t.string :ua_hash
      t.string :kind, null: false
      t.datetime :created_at, null: false
    end

    add_index :download_gate_events, :resource_id, if_not_exists: true
    add_index :download_gate_events, :created_at, if_not_exists: true
    add_index :download_gate_events, :kind, if_not_exists: true
  end
end
