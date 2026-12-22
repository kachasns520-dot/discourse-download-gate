export default {
  resource: "admin.adminPlugins.show",
  path: "/plugins",

  map() {
    this.route("download-gate", { path: "download-gate" }, function () {
      this.route("new");
      this.route("edit", { path: "/:id/edit" });
    });
  },
};
