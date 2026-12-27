# frozen_string_literal: true

class AddWpFieldsToDownloadGateResources < ActiveRecord::Migration[8.1]
  def change
    add_column :download_gate_resources, :wp_post_id, :integer, if_not_exists: true
    add_column :download_gate_resources, :wp_url, :string, if_not_exists: true
    add_column :download_gate_resources, :file_name, :string, if_not_exists: true
    add_index :download_gate_resources, :wp_post_id, unique: true, if_not_exists: true
  end
end
