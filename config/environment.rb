# Load the Rails application.
require_relative "application"

# Native local extensions (N-06, spec/11 §8) load here, at a server's start only and before Rails initializes, so Rails
# sets each engine up as it does an official one; a failure leaves that one out and Brain starts without it, and one that
# hangs has this process start again without it (Watchdog).
require_relative "../lib/brain/native_extensions"
Brain::NativeExtensions.boot(bound: Brain::NativeExtensions::Watchdog.new) if Brain::NativeExtensions.boot?

# Initialize the Rails application.
Rails.application.initialize!
