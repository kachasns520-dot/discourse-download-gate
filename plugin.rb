# frozen_string_literal: true

# name: discourse-download-gate
# about: 来源凭证门禁与帖子内下载入口
# version: 1.0.0
# authors: kpann
# required_version: 2026.10.0

enabled_site_setting :download_gate_enabled
register_asset "stylesheets/download-gate.scss"
register_asset "stylesheets/admin-download-gate.scss", :admin

add_admin_route "download_gate.admin.title", "download-gate", use_new_show_route: true

module ::DiscourseDownloadGate
  PLUGIN_NAME = "discourse-download-gate"
end

require_relative "lib/discourse_download_gate/secret"
require_relative "lib/discourse_download_gate/token"
require_relative "lib/discourse_download_gate/cipher"
require_relative "lib/discourse_download_gate/session_store"
require_relative "lib/discourse_download_gate/throttle"
require_relative "lib/discourse_download_gate/topic_resolver"

after_initialize do
  require_relative "app/models/download_gate_resource"
  require_relative "app/models/download_gate_mirror"
  require_relative "app/models/download_gate_event"
  require_relative "app/controllers/discourse_download_gate/base_controller"
  require_relative "app/controllers/discourse_download_gate/claims_controller"
  require_relative "app/controllers/discourse_download_gate/statuses_controller"
  require_relative "app/controllers/discourse_download_gate/reveals_controller"
  require_relative "app/controllers/discourse_download_gate/demos_controller"
  require_relative "app/controllers/discourse_download_gate/admin/base_controller"
  require_relative "app/controllers/discourse_download_gate/admin/resources_controller"
  require_relative "app/controllers/discourse_download_gate/admin/imports_controller"
  require_relative "app/controllers/discourse_download_gate/admin/topics_controller"
  require_relative "app/controllers/discourse_download_gate/admin/exports_controller"
  require_relative "app/controllers/discourse_download_gate/admin/events_controller"
  require_relative "app/controllers/discourse_download_gate/admin_pages_controller"
  require_relative "app/controllers/discourse_download_gate/syncs_controller"
  require_relative "app/controllers/discourse_download_gate/tickets_controller"
  require_relative "app/controllers/discourse_download_gate/entries_controller"
  require_relative "app/jobs/scheduled/download_gate_maintenance"

  Discourse::Application.routes.append do
    scope "/admin/plugins/discourse-download-gate", constraints: AdminConstraint.new do
      get "/download-gate" => "discourse_download_gate/admin_pages#show"
      get "/download-gate/new" => "discourse_download_gate/admin_pages#show"
      get "/download-gate/:id/edit" => "discourse_download_gate/admin_pages#show"
    end

    post "/dl/sync" => "discourse_download_gate/syncs#create"
    post "/dl/ticket" => "discourse_download_gate/tickets#create"
    get "/dl/e/:code" => "discourse_download_gate/entries#show"
    post "/dl/v1/claim" => "discourse_download_gate/claims#create"
    post "/dl/v1/status" => "discourse_download_gate/statuses#create"
    post "/dl/v1/reveal" => "discourse_download_gate/reveals#create"
    get "/dl/demo/:resource_key" => "discourse_download_gate/demos#show"

    get "/dl/admin/resources" => "discourse_download_gate/admin/resources#index"
    get "/dl/admin/resources/:id" => "discourse_download_gate/admin/resources#show"
    post "/dl/admin/resources" => "discourse_download_gate/admin/resources#create"
    put "/dl/admin/resources/:id" => "discourse_download_gate/admin/resources#update"
    delete "/dl/admin/resources/:id" => "discourse_download_gate/admin/resources#destroy"
    post "/dl/admin/resources/:id/toggle" => "discourse_download_gate/admin/resources#toggle"
    post "/dl/admin/import" => "discourse_download_gate/admin/imports#create"
    get "/dl/admin/topics/lookup" => "discourse_download_gate/admin/topics#show"
    get "/dl/admin/export" => "discourse_download_gate/admin/exports#index"
    get "/dl/admin/events" => "discourse_download_gate/admin/events#index"
    delete "/dl/admin/events" => "discourse_download_gate/admin/events#destroy"
  end
end
