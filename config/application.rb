require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
# require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

# Official extensions are Rails engines, one per folder of extensions/ (N-02, spec/11 §1). Their engines load before
# the app boots, as a gem's would; Brain::Extensions.load_official then reads their manifests and points.
Dir[File.expand_path("../extensions/*/lib/*/engine.rb", __dir__)].sort.each { require it }

require_relative "../lib/brain/constants"
require_relative "../lib/brain/machine_zone"

module Brain
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # The version that answers, on every response and so on /up: the updater checks that the Brain it started is the one it
    # installed, not an older one that was already up (spec/08 §5).
    config.action_dispatch.default_headers = config.action_dispatch.default_headers.merge("X-Brain-Version" => Brain::Constants::VERSION)

    # Brain::NativeExtensions runs before Rails initializes (config/environment.rb), so it is required, not autoloaded.
    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks active_storage brain/launcher/icons brain/native_extensions brain/native_extensions.rb])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # The hours of config/recurring.yml are the machine's (B-14), as Current.zone is: without this, Solid Queue reads
    # them in `config.time_zone`, UTC (issue #83). Read once, at boot; a machine that changes zone changes it at the
    # next start.
    config.solid_queue.time_zone = Brain::MachineZone.zone

    config.i18n.default_locale = :"pt-BR"
    config.i18n.available_locales = [ :"pt-BR", :en ]

    # Active Storage keeps the originals, but its routes are not drawn (#231, spec/01 §8): they take uploads and serve
    # files outside ApplicationController, so with neither session nor token. Baixar streams through
    # Documents::DownloadsController, and nothing builds a blob URL.
    config.active_storage.draw_routes = false
    # Brain makes no variant and reads no picture's measures, so no image or video library opens a file of the owner's (P10-01a).
    config.active_storage.variant_processor = :disabled
    config.active_storage.analyzers = []
    config.active_storage.previewers = []

    # The bakery-demo preview signs its demo owner in on arrival (Q-09 A). Only the preview's environment sets
    # BRAIN_PREVIEW=1; without it, a run of any environment has no such switch.
    config.x.preview = ENV["BRAIN_PREVIEW"] == "1"

    # The throwaway demo (P-17, spec/08 §4), which only its supervisor starts (Brain::Demo::Environment). It is a Brain in
    # production with a data folder, so whatever reaches past that folder asks this first.
    config.x.demo = ENV["BRAIN_DEMO"] == "1"

    # The owner's socket takes its commands in the order the page sent them (E-13, #303). A visit that replaces the
    # body unsubscribes the owner's stream and subscribes it again, and Action Cable runs each command on its worker
    # pool: with more than one worker, a busy moment ran the subscribe while the unsubscribe was still under way, so the
    # subscribe found the stream held and did nothing, the unsubscribe then dropped it, and every change sent until the
    # page asked again (half a second on) never reached it. One worker keeps them in order, and the streams too; one
    # owner's few tabs need no more.
    config.action_cable.worker_pool_size = 1
  end
end
