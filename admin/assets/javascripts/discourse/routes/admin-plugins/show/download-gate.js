import  DiscourseRoute from "discourse/routes/discourse";
import { ajax } from "discourse/lib/ajax";

export default class AdminPluginsShowDownloadGateIndex extends DiscourseRoute {
  model() {
    return ajax("/dl/admin/resources");
  }
}
