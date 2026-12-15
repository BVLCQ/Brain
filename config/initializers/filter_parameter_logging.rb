# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # A Credential's value is write-only (ADR-0004). Listed here, it is filtered before the model is ever loaded.
  "credential.value",
  # The launcher's one-time sign-in code (spec/01 §8), matched whole so other codes (TASK-0146) stay in the log.
  /\Acode\z/
]
