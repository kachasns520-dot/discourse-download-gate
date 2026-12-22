import { withPluginApi } from "discourse/lib/plugin-api";

const PLUGIN_ID = "download-gate";

export default {
  name: "download-gate-admin-nav",

  initialize(container) {
    const currentUser = container.lookup("service:current-user");

    if (!currentUser?.admin) {
      return;
    }

    withPluginApi((api) => {
      api.addAdminPluginConfigurationNav(PLUGIN_ID, [
        {
          label: "download_gate.admin.title",
          route: "adminPlugins.show.download-gate",
          description: "download_gate.admin.description",
        },
      ]);
    });
  },
};
