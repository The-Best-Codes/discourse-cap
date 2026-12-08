# frozen_string_literal: true

# name: discourse-cap
# about: Protect signup, login and any other action with Cap (https://trycap.dev), the self-hosted proof-of-work CAPTCHA
# version: 1.0.0
# authors: discourse-cap contributors
# url: https://github.com/The-Best-Codes/discourse-cap
# required_version: 3.4.0

enabled_site_setting :cap_enabled

register_asset "stylesheets/discourse-cap.scss"

require_relative "lib/discourse_cap"

after_initialize do
  reloadable_patch { ApplicationController.include(DiscourseCap::ControllerExtension) }
end
