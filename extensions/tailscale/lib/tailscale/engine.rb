module Tailscale
  # The official `tailscale` extension (N-14, N-02, ADR-0035): the owner's phone reaches this Brain through his own Tailscale. Only
  # the public extension API is used (spec/11 §4).
  class Engine < ::Rails::Engine
    isolate_namespace Tailscale

    def self.register_points(ext)
      ext.phone_way :tailnet, with: "Tailscale::PhoneWay"
      ext.health_check :way, label: "tailscale.health.label", with: "Tailscale::WayHealth"
    end
  end
end
