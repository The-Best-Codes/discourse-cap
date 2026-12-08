import Component from "@glimmer/component";
import { service } from "@ember/service";
import loadScript from "discourse/lib/load-script";
import { loadCapWidget } from "../lib/cap-client";

export default class CapWidget extends Component {
  @service siteSettings;

  constructor() {
    super(...arguments);
    loadCapWidget(this.siteSettings.cap_widget_script_url, loadScript);
  }

  <template>
    <div class="discourse-cap">
      <cap-widget
        class="discourse-cap-widget"
        data-cap-api-endpoint={{this.siteSettings.cap_endpoint}}
      ></cap-widget>
    </div>
  </template>
}
