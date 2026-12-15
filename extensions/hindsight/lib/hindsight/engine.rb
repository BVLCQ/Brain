module Hindsight
  # The official `hindsight` extension (N-02, spec/05): Hindsight 1.3 as Brain's memory provider. Its code reaches the
  # Core only through the public extension API, Brain::Extensions.
  class Engine < ::Rails::Engine
    isolate_namespace Hindsight

    def self.register_points(ext)
      ext.memory_provider :hindsight, provider: "Hindsight::Provider"
    end
  end
end
