# Marks each write of a plain string to a place that makes HTML of it (innerHTML, DOMParser…), and stops none: the system tests keep the
# list (test/support/trusted_types.rb). In the test environment alone: Turbo itself writes such strings, so enforcing would take a policy
# that lets everything by, and nobody reads a report in the owner's browser. It names nowhere to report to. From Fizzy's
# config/initializers/content_security_policy.rb.
class TrustedTypesReportOnly
  DIRECTIVE = "require-trusted-types-for 'script'"

  def initialize(app)
    @app = app
  end

  def call(env)
    @app.call(env).tap do |_status, headers, _body|
      headers["content-security-policy-report-only"] = DIRECTIVE if headers["content-type"].to_s.start_with?("text/html")
    end
  end
end

# A strict Content Security Policy (spec/01 §8): no inline script but the importmap's, which carries the request's
# nonce, and no framing. Adapted from Fizzy's config/initializers/content_security_policy.rb.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.script_src :self
    policy.connect_src :self
    policy.style_src :self, :unsafe_inline
    policy.img_src :self, :data
    policy.font_src :self, :data
    policy.object_src :none
    policy.base_uri :none
    policy.form_action :self
    policy.frame_ancestors :none
  end

  config.content_security_policy_nonce_generator = ->(request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[ script-src ]

  # Every response carries the policy, so frame-ancestors 'none' holds for public files, error pages and refusals too:
  # the policy is written outermost, after every other middleware has answered.
  config.middleware.move_before ActionDispatch::HostAuthorization, ActionDispatch::ContentSecurityPolicy::Middleware
  config.middleware.insert_before ActionDispatch::HostAuthorization, TrustedTypesReportOnly if Rails.env.test?
end
