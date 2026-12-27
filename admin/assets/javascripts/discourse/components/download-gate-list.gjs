import  Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";

const FILTERS = ["all", "active", "paused", "expiring", "expired", "empty"];

function daysUntil(value) {
  if (!value) {
    return null;
  }

  const diff = new Date(value).getTime() - Date.now();
  return Math.ceil(diff / 86400000);
}

export default class DownloadGateList extends Component {
  @service router;
  @service dialog;

  @tracked query = "";
  @tracked filter = "all";
  @tracked busyId = null;
  @tracked data;
  @tracked events = [];
  @tracked eventTotal = 0;
  @tracked eventsLoaded = false;
  @tracked showEvents = false;

  constructor(owner, args) {
    super(owner, args);
    this.data = args.data;
  }

  get counts() {
    return this.data?.counts || {};
  }

  get filterOptions() {
    return FILTERS.map((id) => ({
      id,
      label: i18n(`download_gate.admin.filters.${id}`),
      count: this.counts[id],
      active: this.filter === id,
    }));
  }

  get rows() {
    const resources = this.data?.resources || [];
    const needle = this.query.trim().toLowerCase();

    return resources
      .filter((resource) => {
        if (needle) {
          const haystack = [resource.resource_key, resource.title, resource.topic?.title]
            .filter(Boolean)
            .join(" ")
            .toLowerCase();

          if (!haystack.includes(needle)) {
            return false;
          }
        }

        const mirrors = resource.mirrors || [];

        switch (this.filter) {
          case "active":
            return resource.status === "active";
          case "paused":
            return resource.status !== "active";
          case "expiring":
            return mirrors.some((mirror) => {
              const days = daysUntil(mirror.expires_at);
              return days !== null && days >= 0 && days <= 7;
            });
          case "expired":
            return mirrors.some(
              (mirror) => mirror.status === "expired" || daysUntil(mirror.expires_at) < 0
            );
          case "empty":
            return mirrors.length === 0;
          default:
            return true;
        }
      })
      .map((resource) => {
        const mirrors = resource.mirrors || [];
        const nearest = mirrors
          .map((mirror) => daysUntil(mirror.expires_at))
          .filter((days) => days !== null)
          .sort((a, b) => a - b)[0];

        return {
          ...resource,
          mirrorCount: mirrors.length,
          expiryLabel:
            nearest === undefined
              ? i18n("download_gate.admin.no_expiry")
              : nearest < 0
                ? i18n("download_gate.admin.expired_ago", { days: Math.abs(nearest) })
                : i18n("download_gate.admin.expires_in", { days: nearest }),
          statusLabel: i18n(`download_gate.admin.status.${resource.status}`),
          badgeClass: `download-gate-badge--${resource.status}`,
          busy: this.busyId === resource.id,
          toggleLabel:
            resource.status === "active"
              ? i18n("download_gate.admin.pause")
              : i18n("download_gate.admin.resume"),
        };
      });
  }

  @action
  onQuery(event) {
    this.query = event.target.value;
  }

  @action
  setFilter(id) {
    this.filter = id;
  }

  @action
  edit(id) {
    this.router.transitionTo("adminPlugins.show.download-gate.edit", id);
  }

  @action
  async toggle(row) {
    this.busyId = row.id;

    try {
      await ajax(`/dl/admin/resources/${row.id}/toggle`, { type: "POST" });
      window.location.reload();
    } finally {
      this.busyId = null;
    }
  }

  @action
  remove(row) {
    this.dialog.yesNoConfirm({
      message: i18n("download_gate.admin.confirm_delete", {
        key: row.resource_key,
      }),
      didConfirm: async () => {
        this.busyId = row.id;

        try {
          await ajax(`/dl/admin/resources/${row.id}`, { type: "DELETE" });
          window.location.reload();
        } finally {
          this.busyId = null;
        }
      },
    });
  }

  @action
  async toggleEvents() {
    this.showEvents = !this.showEvents;

    if (!this.showEvents || this.eventsLoaded) {
      return;
    }

    const result = await ajax("/dl/admin/events", { type: "GET" });
    this.events = (result.events || []).map((item) => ({
      ...item,
      kindLabel: i18n(`download_gate.admin.events.kinds.${item.kind}`),
    }));
    this.eventTotal = result.total || 0;
    this.eventsLoaded = true;
  }

  @action
  clearEvents() {
    this.dialog.yesNoConfirm({
      message: i18n("download_gate.admin.events.confirm_clear"),
      didConfirm: async () => {
        await ajax("/dl/admin/events", { type: "DELETE" });
        this.events = [];
        this.eventTotal = 0;
        this.eventsLoaded = true;
      },
    });
  }

  <template>
    <div class="download-gate-toolbar">
      <input
        class="input-large"
        placeholder={{i18n "download_gate.admin.search"}}
        type="search"
        value={{this.query}}
        {{on "input" this.onQuery}}
      />
      <a
        class="btn btn-default download-gate-export"
        href="/dl/admin/export"
        rel="noopener noreferrer"
        target="_blank"
      >{{i18n "download_gate.admin.export"}}</a>
    </div>

    <div class="download-gate-filters">
      {{#each this.filterOptions as |option|}}
        <button
          class="btn btn-default download-gate-filter"
          disabled={{option.active}}
          type="button"
          {{on "click" (fn this.setFilter option.id)}}
        >
          {{option.label}}
          {{#if option.count}}
            <span class="download-gate-count">{{option.count}}</span>
          {{/if}}
        </button>
      {{/each}}
    </div>

    {{#if this.rows.length}}
      <table class="d-table download-gate-table">
        <thead>
          <tr>
            <th>{{i18n "download_gate.admin.columns.key"}}</th>
            <th>{{i18n "download_gate.admin.columns.topic"}}</th>
            <th>{{i18n "download_gate.admin.columns.mirrors"}}</th>
            <th>{{i18n "download_gate.admin.columns.expires"}}</th>
            <th>{{i18n "download_gate.admin.columns.status"}}</th>
            <th></th>
          </tr>
        </thead>
        <tbody>
          {{#each this.rows as |row|}}
            <tr>
              <td><code>{{row.resource_key}}</code></td>
              <td>
                {{#if row.topic}}
                  <a
                    href={{row.topic.url}}
                    rel="noopener noreferrer"
                    target="_blank"
                  >{{row.topic.title}}</a>
                {{else}}
                  <span class="download-gate-muted">#{{row.topic_id}}</span>
                {{/if}}
              </td>
              <td>{{row.mirrorCount}}</td>
              <td>{{row.expiryLabel}}</td>
              <td>
                <span class="download-gate-badge {{row.badgeClass}}">{{row.statusLabel}}</span>
              </td>
              <td class="download-gate-actions">
                <button
                  class="btn btn-default btn-small"
                  type="button"
                  {{on "click" (fn this.edit row.id)}}
                >{{i18n "download_gate.admin.edit"}}</button>
                <button
                  class="btn btn-default btn-small"
                  disabled={{row.busy}}
                  type="button"
                  {{on "click" (fn this.toggle row)}}
                >{{row.toggleLabel}}</button>
                <button
                  class="btn btn-danger btn-small"
                  disabled={{row.busy}}
                  type="button"
                  {{on "click" (fn this.remove row)}}
                >{{i18n "download_gate.admin.delete"}}</button>
              </td>
            </tr>
          {{/each}}
        </tbody>
      </table>
    {{else}}
      <div class="admin-config-area-empty-list download-gate-empty">
        <p>{{i18n "download_gate.admin.empty"}}</p>
      </div>
    {{/if}}

    <div class="download-gate-events">
      <button
        class="btn btn-default download-gate-events-toggle"
        type="button"
        {{on "click" this.toggleEvents}}
      >{{i18n "download_gate.admin.events.title"}} ({{this.eventTotal}})</button>

      {{#if this.showEvents}}
        {{#if this.events.length}}
        <table class="d-table download-gate-events-table">
          <thead>
            <tr>
              <th>{{i18n "download_gate.admin.events.time"}}</th>
              <th>{{i18n "download_gate.admin.events.kind"}}</th>
              <th>{{i18n "download_gate.admin.events.resource"}}</th>
              <th>{{i18n "download_gate.admin.events.topic"}}</th>
              <th>{{i18n "download_gate.admin.events.user"}}</th>
            </tr>
          </thead>
          <tbody>
            {{#each this.events as |event|}}
              <tr>
                <td>{{event.created_at}}</td>
                <td>{{event.kindLabel}}</td>
                <td>{{event.resource_id}}</td>
                <td>{{event.topic_id}}</td>
                <td>{{event.user_id}}</td>
              </tr>
            {{/each}}
          </tbody>
        </table>
        <button
          class="btn btn-danger btn-small download-gate-clear-events"
          type="button"
          {{on "click" this.clearEvents}}
        >{{i18n "download_gate.admin.events.clear"}}</button>
      {{else}}
        <p class="download-gate-muted">{{i18n "download_gate.admin.events.empty"}}</p>
      {{/if}}
      {{/if}}
    </div>
  </template>
}
