import  Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";
import  AdminConfigAreaCard from "discourse/admin/components/admin-config-area-card";
import  BackButton from "discourse/components/back-button";
import  DPageSubheader from "discourse/ui-kit/d-page-subheader";

const PROVIDERS = [
  "baidu",
  "quark",
  "aliyun",
  "lanzou",
  "pan123",
  "google",
  "mega",
  "onedrive",
  "other",
];

export default class DownloadGateForm extends Component {
  @service router;

  @tracked resourceKey = "";
  @tracked title = "";
  @tracked note = "";
  @tracked status = "active";
  @tracked topicId = null;
  @tracked topicTitle = "";
  @tracked topicQuery = "";
  @tracked mirrors = [];
  @tracked saving = false;
  @tracked error = null;

  constructor(owner, args) {
    super(owner, args);

    const resource = args.resource || {};

    this.resourceKey = resource.resource_key || "";
    this.title = resource.title || "";
    this.note = resource.note || "";
    this.status = resource.status || "active";
    this.topicId = resource.topic?.id || null;
    this.topicTitle = resource.topic?.title || "";
    this.topicQuery =
      resource.topic?.url || (resource.topic_id ? String(resource.topic_id) : "");
    this.mirrors = (resource.mirrors || []).map((mirror) => ({
      id: mirror.id,
      provider: mirror.provider || "baidu",
      label: mirror.label || "",
      url: mirror.url || "",
      code: mirror.code || "",
      expires_at: mirror.expires_at
        ? String(mirror.expires_at).slice(0, 10)
        : "",
      status: mirror.status || "active",
    }));
  }

  get isEdit() {
    return Boolean(this.args.resource?.id);
  }

  get providerOptions() {
    return PROVIDERS.map((id) => ({
      id,
      label: i18n(`download_gate.providers.${id}`),
    }));
  }

  @action
  onField(field, event) {
    this[field] = event.target.value;
  }

  @action
  async lookupTopic() {
    const query = this.topicQuery.trim();

    if (!query) {
      return;
    }

    this.error = null;

    try {
      const result = await ajax(
        "/dl/admin/topics/lookup?q=" + encodeURIComponent(query)
      );

      if (result.topic) {
        this.topicId = result.topic.id;
        this.topicTitle = result.topic.title;
      } else {
        this.topicId = null;
        this.topicTitle = "";
        this.error = i18n("download_gate.admin.topic_not_found");
      }
    } catch (e) {
      this.error = i18n("download_gate.admin.topic_not_found");
    }
  }

  @action
  addMirror() {
    this.mirrors = [
      ...this.mirrors,
      {
        id: null,
        provider: "baidu",
        label: "",
        url: "",
        code: "",
        expires_at: "",
        status: "active",
      },
    ];
  }

  @action
  removeMirror(index) {
    this.mirrors = this.mirrors.filter((_, i) => i !== index);
  }

  @action
  updateMirror(index, field, event) {
    const value = event.target.value;
    this.mirrors = this.mirrors.map((mirror, i) =>
      i === index ? { ...mirror, [field]: value } : mirror
    );
  }

  @action
  cancel() {
    this.router.transitionTo("adminPlugins.show.download-gate");
  }

  @action
  async save(event) {
    event.preventDefault();
    this.error = null;

    if (!this.resourceKey.trim()) {
      this.error = i18n("download_gate.admin.key_required");
      return;
    }

    if (!this.topicId) {
      this.error = i18n("download_gate.admin.topic_required");
      return;
    }

    this.saving = true;

    const payload = {
      resource_key: this.resourceKey.trim(),
      title: this.title.trim(),
      note: this.note,
      status: this.status,
      topic_id: this.topicId,
      mirrors: this.mirrors.map((mirror, index) => ({
        id: mirror.id,
        provider: mirror.provider,
        label: mirror.label,
        url: mirror.url,
        code: mirror.code,
        expires_at: mirror.expires_at,
        status: mirror.status,
        position: index,
      })),
    };

    try {
      if (this.isEdit) {
        await ajax("/dl/admin/resources/" + this.args.resource.id, {
          type: "PUT",
          data: payload,
        });
      } else {
        await ajax("/dl/admin/resources", { type: "POST", data: payload });
      }

      this.router.transitionTo("adminPlugins.show.download-gate");
    } catch (e) {
      const errors =
        e?.errors || e?.responseJSON?.errors || e?.jqXHR?.responseJSON?.errors;

      this.error = Array.isArray(errors)
        ? errors.join("，")
        : i18n("download_gate.admin.save_failed");
    } finally {
      this.saving = false;
    }
  }

  <template>
    <BackButton
      @label="download_gate.admin.back"
      @route="adminPlugins.show.download-gate"
    />

    <DPageSubheader
      @titleLabel={{if
        this.isEdit
        (i18n "download_gate.admin.edit_title")
        (i18n "download_gate.admin.new_title")
      }}
    />

    <form class="download-gate-form" {{on "submit" this.save}}>
      <AdminConfigAreaCard
        @translatedHeading={{i18n "download_gate.admin.section_basic"}}
      >
        <:content>
        <div class="control-group">
          <label class="control-label">{{i18n "download_gate.admin.fields.key"}}</label>
          <div class="controls">
            <input
              type="text"
              class="input-large"
              value={{this.resourceKey}}
              placeholder="ive-after-like-4k"
              {{on "change" (fn this.onField "resourceKey")}}
            />
            <p class="help">{{i18n "download_gate.admin.fields.key_help"}}</p>
          </div>
        </div>

        <div class="control-group">
          <label class="control-label">{{i18n "download_gate.admin.fields.topic"}}</label>
          <div class="controls download-gate-topic">
            <input
              type="text"
              class="input-large"
              value={{this.topicQuery}}
              placeholder={{i18n "download_gate.admin.fields.topic_placeholder"}}
              {{on "change" (fn this.onField "topicQuery")}}
            />
            <button
              type="button"
              class="btn btn-default"
              {{on "click" this.lookupTopic}}
            >{{i18n "download_gate.admin.fields.lookup"}}</button>
          </div>
          {{#if this.topicTitle}}
            <p class="help download-gate-topic-result">
              {{i18n "download_gate.admin.fields.topic_selected"}}
              <strong>{{this.topicTitle}}</strong>
            </p>
          {{/if}}
        </div>

        <div class="control-group">
          <label class="control-label">{{i18n "download_gate.admin.fields.title"}}</label>
          <div class="controls">
            <input
              type="text"
              class="input-large"
              value={{this.title}}
              {{on "change" (fn this.onField "title")}}
            />
            <p class="help">{{i18n "download_gate.admin.fields.title_help"}}</p>
          </div>
        </div>

        <div class="control-group">
          <label class="control-label">{{i18n "download_gate.admin.fields.status"}}</label>
          <div class="controls">
            <select
              class="input-medium"
              value={{this.status}}
              {{on "change" (fn this.onField "status")}}
            >
              <option value="active">{{i18n "download_gate.admin.status.active"}}</option>
              <option value="paused">{{i18n "download_gate.admin.status.paused"}}</option>
              <option value="archived">{{i18n "download_gate.admin.status.archived"}}</option>
            </select>
          </div>
        </div>

        <div class="control-group">
          <label class="control-label">{{i18n "download_gate.admin.fields.note"}}</label>
          <div class="controls">
            <textarea
              class="input-large"
              rows="3"
              value={{this.note}}
              {{on "change" (fn this.onField "note")}}
            ></textarea>
          </div>
        </div>
        </:content>
      </AdminConfigAreaCard>

      <AdminConfigAreaCard
        @translatedHeading={{i18n "download_gate.admin.section_mirrors"}}
        @translatedDescription={{i18n "download_gate.admin.section_mirrors_help"}}
      >
        <:content>
        {{#each this.mirrors as |mirror index|}}
          <div class="download-gate-mirror-row">
            <select
              class="input-small"
              value={{mirror.provider}}
              {{on "change" (fn this.updateMirror index "provider")}}
            >
              {{#each this.providerOptions as |provider|}}
                <option value={{provider.id}}>{{provider.label}}</option>
              {{/each}}
            </select>

            <input
              type="text"
              class="input-medium"
              placeholder={{i18n "download_gate.admin.fields.mirror_label"}}
              value={{mirror.label}}
              {{on "change" (fn this.updateMirror index "label")}}
            />

            <input
              type="url"
              class="input-large"
              placeholder="https://..."
              value={{mirror.url}}
              {{on "change" (fn this.updateMirror index "url")}}
            />

            <input
              type="text"
              class="input-small"
              placeholder={{i18n "download_gate.admin.fields.code"}}
              value={{mirror.code}}
              {{on "change" (fn this.updateMirror index "code")}}
            />

            <input
              type="date"
              class="input-small"
              value={{mirror.expires_at}}
              {{on "change" (fn this.updateMirror index "expires_at")}}
            />

            <button
              type="button"
              class="btn btn-danger btn-small"
              {{on "click" (fn this.removeMirror index)}}
            >{{i18n "download_gate.admin.remove"}}</button>
          </div>
        {{else}}
          <p class="download-gate-muted">{{i18n "download_gate.admin.no_mirrors"}}</p>
        {{/each}}

        <button
          type="button"
          class="btn btn-default download-gate-add-mirror"
          {{on "click" this.addMirror}}
        >{{i18n "download_gate.admin.add_mirror"}}</button>
        </:content>
      </AdminConfigAreaCard>

      {{#if this.error}}
        <div class="alert alert-error">{{this.error}}</div>
      {{/if}}

      <div class="download-gate-form-actions">
        <button
          type="submit"
          class="btn btn-primary"
          disabled={{this.saving}}
        >{{i18n "download_gate.admin.save"}}</button>
        <button
          type="button"
          class="btn btn-default"
          {{on "click" this.cancel}}
        >{{i18n "download_gate.admin.cancel"}}</button>
      </div>
    </form>
  </template>
}
