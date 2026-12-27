import { ajax } from "discourse/lib/ajax";
import { withPluginApi } from "discourse/lib/plugin-api";
import { i18n } from "discourse-i18n";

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

function copyWithExecCommand(text) {
  const area = document.createElement("textarea");
  area.value = text;
  area.style.position = "fixed";
  area.style.opacity = "0";
  area.style.left = "-9999px";
  document.body.appendChild(area);
  area.focus();
  area.select();

  let copied;
  try {
    copied = document.execCommand("copy");
  } catch {
    copied = false;
  }
  area.remove();
  return copied;
}

async function copyText(text) {
  if (navigator.clipboard?.writeText) {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch {
      return copyWithExecCommand(text);
    }
  }

  return copyWithExecCommand(text);
}

function buildPanel(wrap, mirrors) {
  wrap.querySelector(".dlg-panel")?.remove();

  const panel = document.createElement("div");
  panel.className = "dlg-panel";

  if (!mirrors.length) {
    const empty = document.createElement("div");
    empty.className = "dlg-note";
    empty.textContent = i18n("download_gate.empty");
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
    open.textContent = i18n("download_gate.open");
    open.addEventListener("click", () => {
      window.open(mirror.url, "_blank", "noopener,noreferrer");
    });
    row.appendChild(open);

    const copy = document.createElement("button");
    copy.type = "button";
    copy.className = "btn btn-default dlg-copy";
    copy.textContent = i18n("download_gate.copy");
    copy.addEventListener("click", async () => {
      const text = mirror.code || "";
      const copied = await copyText(text);
      if (copied) {
        copy.textContent = i18n("download_gate.copied");
        window.setTimeout(() => {
          copy.textContent = i18n("download_gate.copy");
        }, 1600);
      } else {
        copy.textContent = i18n("download_gate.manual_copy", { code: text });
        copy.title = text;
      }
    });
    row.appendChild(copy);

    if (!mirror.code) {
      copy.style.display = "none";
    }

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
    .catch((error) => {
      const note = document.createElement("div");
      note.className = "dlg-note";
      const status = error?.status || error?.jqXHR?.status;
      note.textContent =
        status === 429 || error?.responseJSON?.error === "rate_limited"
          ? i18n("download_gate.rate_limited")
          : i18n("download_gate.failed");
      wrap.appendChild(note);
    });
}

function mountTarget(element) {
  const post = element.closest(".topic-post");
  const contents = post?.querySelector(".topic-body .contents, .post-contents");
  return contents || post || element.parentElement || element;
}

function hasGrantHint(topicId) {
  return document.cookie.split(";").some((part) => {
    const [name, value] = part.trim().split("=");
    if (name !== "dlg_hint" || !value) {
      return false;
    }
    return decodeURIComponent(value)
      .split(",")
      .map(Number)
      .includes(Number(topicId));
  });
}

function ensurePlaceholder(element) {
  const target = mountTarget(element);

  if (!target || target.querySelector("." + WRAP_CLASS)) {
    return;
  }

  const wrap = document.createElement("div");
  wrap.className = `${WRAP_CLASS} dlg-ad-isolated dlg-placeholder`;

  const actions = document.createElement("div");
  actions.className = "dlg-actions";

  const button = document.createElement("button");
  button.type = "button";
  button.className = "btn btn-primary dlg-trigger";
  button.disabled = true;
  button.textContent = i18n("download_gate.button");
  actions.appendChild(button);
  wrap.appendChild(actions);
  target.appendChild(wrap);
}

function mount(element, items) {
  const target = mountTarget(element);
  const existing = target?.querySelector("." + WRAP_CLASS);

  if (!target || (existing && !existing.classList.contains("dlg-placeholder"))) {
    return;
  }

  const wrap = existing || document.createElement("div");
  if (existing) {
    wrap.classList.remove("dlg-placeholder");
    wrap.replaceChildren();
  } else {
    wrap.className = `${WRAP_CLASS} dlg-ad-isolated`;
  }

  const actions = document.createElement("div");
  actions.className = "dlg-actions";

  items.forEach((item) => {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "btn btn-primary dlg-trigger";
    button.textContent = item.label || i18n("download_gate.button");
    if (item.file_name) {
      button.title = item.file_name;
    }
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
      } else {
        mountTarget(element)?.querySelector(".dlg-placeholder")?.remove();
      }
    })
    .catch(() => {});
}

export default {
  name: "download-gate",

  initialize() {
    const claiming = claimFromHash();

    withPluginApi((api) => {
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

          if (hasGrantHint(topicId)) {
            ensurePlaceholder(element);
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
