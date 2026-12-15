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
end
