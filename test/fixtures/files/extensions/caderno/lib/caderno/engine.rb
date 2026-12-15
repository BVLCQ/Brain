module Caderno
  # A test-only extension (P1-07): it registers a memory provider, through the public extension API only.
  class Engine < ::Rails::Engine
    isolate_namespace Caderno

    def self.register_points(ext)
      ext.memory_provider :caderno, provider: "Caderno::Provider"
    end
  end
end
