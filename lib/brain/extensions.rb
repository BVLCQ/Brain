module Brain
  # The public extension API (N-02, spec/11 §3). An official extension names nothing of the Core but this module, and
  # test/static/extensions_public_api_test.rb holds it to that:
  # - its engine's `register_points(ext)` receives a Points, through which it registers into the registry;
  # - its record types inherit Record, which brings codes, events and provenance;
  # - its subscribers receive an Event, a frozen copy of what happened;
  # - a broken rule raises Refused.
  module Extensions
    # Official extensions ship in this repository, one Rails engine per folder (spec/11 §1). config/application.rb
    # requires their engines before boot, so Rails sets them up like any engine.
    OFFICIAL = "extensions"

    # The Brain release a manifest's `requires_brain` is judged against (spec/11 §4).
    BRAIN_VERSION = "3.0.0"

    class << self
      # The points every loaded extension registered. The Core reads it: Codes for prefixes, Event for subscribers.
      attr_accessor :registry

      # Read again on every boot and code reload, so the registry always matches the manifests on disk.
      def load_official
        self.registry = Registry.new.tap { Loader.new(it).load(Rails.root.join(OFFICIAL)) }
      end
    end

    self.registry = Registry.new
  end
end
