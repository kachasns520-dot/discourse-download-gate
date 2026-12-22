# frozen_string_literal: true

class AddWpFieldsToDownloadGateResources < ActiveRecord::Migration[8.1]
  def change
    add_column :download_gate_resources, :wp_post_id, :integer
    add_column :download_gate_resources, :wp_url, :string
    add_column :download_gate_resources, :file_name, :string
    add_index :download_gate_resources, :wp_post_id, unique: true
  end
end
