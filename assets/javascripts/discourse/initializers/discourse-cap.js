import loadScript from "discourse/lib/load-script";
import { withPluginApi } from "discourse/lib/plugin-api";
import CapWidget from "../components/cap-widget";
import { installCapAjax } from "../lib/cap-client";

export default {
  name: "discourse-cap",

  initialize(container) {
    const settings = container.lookup("service:site-settings");
    if (!settings.cap_enabled || !settings.cap_endpoint) {
      return;
    }

    installCapAjax(window.jQuery, settings, loadScript);

    if (!settings.cap_show_widget) {
      return;
    }

    withPluginApi((api) => {
      if (settings.cap_protect_signup) {
        api.renderInOutlet("create-account-after-user-fields", CapWidget);
      }
      if (settings.cap_protect_login) {
        api.renderInOutlet("login-after-modal-footer", CapWidget);
      }
      if (settings.cap_protect_signup || settings.cap_protect_login) {
        api.renderInOutlet("code-login-email-step-fields", CapWidget);
      }
    });
  },
};
