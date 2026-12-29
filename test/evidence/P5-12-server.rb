# The server P5-12's pictures are taken from: the app as it answers on an Intel Mac, whatever machine this is. Only the processor
# is made up, for this process alone, and no job runs in it. In the checkout: ruby test/evidence/P5-12-server.rb 3204
ENV.delete("SOLID_QUEUE_IN_PUMA")
APP_PATH = File.expand_path("../../config/application", __dir__)
require_relative "../../config/boot"
require APP_PATH
require "rails/command"

Rails.application.config.to_prepare do
  Brain::Platform.instance_variable_set(:@current, Brain::Platform.new("intel_mac"))
end

Rails::Command.invoke :server, [ "-p", ARGV.fetch(0, "3204"), "-P", "tmp/pids/evidence-p5-12.pid" ]
