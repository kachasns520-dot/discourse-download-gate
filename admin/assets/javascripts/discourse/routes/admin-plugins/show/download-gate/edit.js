import { ajax } from "discourse/lib/ajax";
import  DiscourseRoute from "discourse/routes/discourse";

export default class AdminPluginsShowDownloadGateEdit extends DiscourseRoute {
  model(params) {
    return ajax(`/dl/admin/resources/${params.id}`);
  }
}
