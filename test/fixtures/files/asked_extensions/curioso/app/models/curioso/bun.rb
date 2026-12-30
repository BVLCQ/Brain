module Curioso
  # A record whose own words are asked for by the Core (⌘K, `find_record`, `records`) and by its history (`histories`).
  class Bun < Brain::Extensions::Record
    after_initialize { Hand.reach("loaded") if Hand.as_loaded }

    def title
      Hand.reach("record")
      super
    end

    def self.retell(event)
      Hand.reach("retell")
      [ [ "bun_baked", event.particulars ] ]
    end
  end
end
