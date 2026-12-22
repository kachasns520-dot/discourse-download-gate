import { withPluginApi } from "discourse/lib/plugin-api";
import { ajax } from "discourse/lib/ajax";
import I18n from "I18n";

const HASH_PREFIX = "#dlg=";
const WRAP_CLASS = "dlg-wrap";

let claimPromise = null;

function clearHash() {
  if (window.location.hash.startsWith(HASH_PREFIX)) {
    history.replaceState(
      null,
      "",
      window.location.pathname + window.location.search
    );
  }
}

function claimFromHash() {
  if (claimPromise) {
    return claimPromise;
  }

  const hash = window.location.hash || "";

  if (!hash.startsWith(HASH_PREFIX)) {
    claimPromise = Promise.resolve(false);
    return claimPromise;
  }

  const token = decodeURIComponent(hash.slice(HASH_PREFIX.length));

  claimPromise = ajax("/dl/v1/claim", { type: "POST", data: { token } })
    .then(() => {
      clearHash();
      return true;
    })
    .catch(() => {
      clearHash();
      return false;
    });

  return claimPromise;
}

function copyText(text) {
  if (navigator.clipboard?.writeText) {
    return navigator.clipboard.writeText(text);
  }

  const area = document.createElement("textarea");
  area.value = text;
  area.style.position = "fixed";
  area.style.opacity = "0";
  document.body.appendChild(area);
  area.select();
  document.execCommand("copy");
  area.remove();
  return Promise.resolve();
}

function buildPanel(wrap, mirrors) {
  wrap.querySelector(".dlg-panel")?.remove();

  const panel = document.createElement("div");
  panel.className = "dlg-panel";

  if (!mirrors.length) {
    const empty = document.createElement("div");
    empty.className = "dlg-note";
    empty.textContent = I18n.t("download_gate.empty");
    panel.appendChild(empty);
    wrap.appendChild(panel);
    return;
  }

  mirrors.forEach((mirror) => {
    const row = document.createElement("div");
    row.className = "dlg-mirror";

    const label = document.createElement("span");
    label.className = "dlg-mirror-label";
    label.textContent = mirror.label;
    row.appendChild(label);

    const open = document.createElement("button");
    open.type = "button";
    open.className = "btn btn-default dlg-open";
    open.textContent = I18n.t("download_gate.open");
    open.addEventListener("click", () => {
      window.open(mirror.url, "_blank", "noopener,noreferrer");
    });
    row.appendChild(open);

    const copy = document.createElement("button");
    copy.type = "button";
    copy.className = "btn btn-default dlg-copy";
    copy.textContent = I18n.t("download_gate.copy");
    copy.addEventListener("click", () => {
      const text = mirror.code
        ? mirror.url + "\n" + I18n.t("download_gate.code_label") + mirror.code
        : mirror.url;
      copyText(text).then(() => {
        copy.textContent = I18n.t("download_gate.copied");
        window.setTimeout(() => {
          copy.textContent = I18n.t("download_gate.copy");
        }, 1600);
      });
    });
    row.appendChild(copy);

    panel.appendChild(row);
  });

  wrap.appendChild(panel);
}

function reveal(wrap, resourceKey) {
  wrap.querySelector(".dlg-panel")?.remove();

  ajax("/dl/v1/reveal", {
    type: "POST",
    data: { resource_key: resourceKey },
  })
    .then((result) => buildPanel(wrap, result.mirrors || []))
    .catch(() => {
      const note = document.createElement("div");
      note.className = "dlg-note";
      note.textContent = I18n.t("download_gate.failed");
      wrap.appendChild(note);
    });
}

function mount(element, items) {
  let target = element;

  if (!target || !target.isConnected) {
    target = document.querySelector(".topic-post .cooked");
  }

  if (!target || target.querySelector("." + WRAP_CLASS)) {
    return;
  }

  const wrap = document.createElement("div");
  wrap.className = WRAP_CLASS;

  const actions = document.createElement("div");
  actions.className = "dlg-actions";

  items.forEach((item) => {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "btn btn-primary dlg-trigger";
    button.textContent = item.label || I18n.t("download_gate.button");
    button.addEventListener("click", () => reveal(wrap, item.resource_key));
    actions.appendChild(button);
  });

  wrap.appendChild(actions);
  target.appendChild(wrap);
}

function tryMount(element, topicId) {
  return ajax("/dl/v1/status", {
    type: "POST",
    data: { topic_id: topicId },
  })
    .then((result) => {
      const items = result.items || [];

      if (items.length) {
        mount(element, items);
      }
    })
    .catch(() => {});
}

export default {
  name: "download-gate",

  initialize() {
    const claiming = claimFromHash();

    withPluginApi("1.0", (api) => {
      api.decorateCookedElement(
        (element, helper) => {
          const post = helper.model;

          if (!post || post.post_number !== 1) {
            return;
          }

          const topicId = post.topic_id;

          if (!topicId) {
            return;
          }

          claiming.then(() => tryMount(element, topicId));
        },
        { onlyStream: true }
      );
    });

    window.addEventListener("hashchange", () => {
      if (!window.location.hash.startsWith(HASH_PREFIX)) {
        return;
      }

      claimPromise = null;
      claimFromHash().then(() => {
        const cooked = document.querySelector(".topic-post .cooked");
        const match = window.location.pathname.match(/\/t\/[^/]+\/(\d+)/);
        const topicId = match ? Number(match[1]) : null;

        if (cooked && topicId) {
          tryMount(cooked, topicId);
        }
      });
    });
  },
};
