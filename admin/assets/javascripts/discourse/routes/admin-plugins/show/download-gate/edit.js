import  DiscourseRoute from "discourse/routes/discourse";
import { ajax } from "discourse/lib/ajax";

export default class AdminPluginsShowDownloadGateEdit extends DiscourseRoute {
  model(params) {
    return ajax(`/dl/admin/resources/${params.id}`);
  }
}
