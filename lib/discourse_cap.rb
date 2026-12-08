# frozen_string_literal: true

require "net/http"
require "json"

module ::DiscourseCap
  SIGNUP_ACTIONS = %w[users#create].freeze
  LOGIN_ACTIONS = %w[session#create users#email_login].freeze
  LOGIN_CODE_ACTIONS = %w[session#create_login_code].freeze
  FORGOT_PASSWORD_ACTIONS = %w[session#forgot_password].freeze

  # These forms show errors from a 200 JSON body instead of a 403.
  ACTIONS_WITH_INLINE_ERRORS = %w[session#create users#create].freeze

  MAX_TOKEN_LENGTH = 1024

  def self.configured?
    SiteSetting.cap_endpoint.present? && SiteSetting.cap_secret.present?
  end

  def self.built_in_protected_actions
    actions = []
    actions += SIGNUP_ACTIONS if SiteSetting.cap_protect_signup
    actions += LOGIN_ACTIONS if SiteSetting.cap_protect_login
    actions += LOGIN_CODE_ACTIONS if SiteSetting.cap_protect_signup || SiteSetting.cap_protect_login
    actions += FORGOT_PASSWORD_ACTIONS if SiteSetting.cap_protect_forgot_password
    actions
  end

  def self.custom_routes
    SiteSetting.cap_protected_routes.to_s.split("|").map(&:strip).reject(&:empty?)
  end

  def self.matches_custom_route?(method, path, controller_action)
    custom_routes.any? { |rule| rule_matches?(rule, method, path, controller_action) }
  end

  # A rule is "posts#create", "POST /posts" or "/posts" (any method), with * as a wildcard.
  def self.rule_matches?(rule, method, path, controller_action)
    is_controller_action_rule = rule.include?("#") && !rule.include?("/")
    return rule == controller_action if is_controller_action_rule

    rule_method, rule_path = rule.include?(" ") ? rule.split(/\s+/, 2) : [nil, rule]
    return false if rule_method && rule_method.upcase != method

    File.fnmatch?(normalize_path(rule_path), path, File::FNM_CASEFOLD)
  end

  def self.normalize_path(path)
    path = path.to_s.strip
    base_path = Discourse.base_path.to_s
    if base_path.present? && path.start_with?("#{base_path}/")
      path = path.delete_prefix(base_path)
    end
    path = path.sub(/\.json\z/, "")
    path = path.chomp("/") if path.length > 1
    path.start_with?("/") ? path : "/#{path}"
  end

  def self.siteverify_uri
    endpoint = SiteSetting.cap_endpoint.strip
    endpoint += "/" unless endpoint.end_with?("/")
    URI.join(endpoint, "siteverify")
  end

  # Returns :ok, :invalid or :unavailable.
  def self.verify(token)
    return :invalid if token.blank? || token.length > MAX_TOKEN_LENGTH

    response = post_to_siteverify(token)
    if response.code.to_i >= 500
      Rails.logger.warn("[discourse-cap] siteverify returned HTTP #{response.code}")
      return :unavailable
    end

    body = parse_json(response.body)
    return :ok if body["success"] == true

    if body["error"].to_s.include?("site key or secret")
      Rails.logger.warn("[discourse-cap] Cap rejected the secret; check the cap_secret setting")
    end
    :invalid
  rescue StandardError => e
    Rails.logger.warn("[discourse-cap] siteverify failed: #{e.class}: #{e.message}")
    :unavailable
  end

  def self.post_to_siteverify(token)
    uri = siteverify_uri
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = 3
    http.read_timeout = 5

    request = Net::HTTP::Post.new(uri.request_uri, "Content-Type" => "application/json")
    request.body = { secret: SiteSetting.cap_secret, response: token }.to_json
    http.request(request)
  end

  def self.parse_json(text)
    JSON.parse(text)
  rescue JSON::ParserError
    {}
  end

  module ControllerExtension
    extend ActiveSupport::Concern

    included { prepend_before_action :require_cap_token }

    private

    def require_cap_token
      return unless cap_applies_to_request?

      case DiscourseCap.verify(submitted_cap_token.to_s)
      when :ok
        nil
      when :unavailable
        reject_without_cap unless SiteSetting.cap_fail_open
      else
        reject_without_cap
      end
    end

    def cap_applies_to_request?
      return false unless SiteSetting.cap_enabled && DiscourseCap.configured?
      return false if request.get? || request.head? || request.options?
      return false if is_api? || is_user_api?
      return true if DiscourseCap.built_in_protected_actions.include?(controller_action)

      custom_route_requested =
        DiscourseCap.matches_custom_route?(
          request.request_method,
          DiscourseCap.normalize_path(request.path),
          controller_action,
        )
      custom_route_requested && !skips_custom_routes?(current_user)
    end

    def skips_custom_routes?(user)
      return false if user.nil?
      user.staff? || user.trust_level >= SiteSetting.cap_skip_trust_level
    end

    def controller_action
      "#{controller_path}##{action_name}"
    end

    def submitted_cap_token
      request.headers["X-Cap-Token"].presence || params["cap-token"].presence
    end

    def reject_without_cap
      response.headers["X-Cap-Required"] = "1"
      message = I18n.t("discourse_cap.verification_failed")

      if DiscourseCap::ACTIONS_WITH_INLINE_ERRORS.include?(controller_action)
        render json: { success: false, error: message, message: message }
      else
        render_json_error(message, status: 403)
      end
    end
  end
end
