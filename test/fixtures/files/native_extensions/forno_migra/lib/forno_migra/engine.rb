module FornoMigra
  # A native local extension that loads, but whose second migration fails (test only).
  class Engine < ::Rails::Engine
    isolate_namespace FornoMigra

    def self.register_points(ext)
    end
  end
end
