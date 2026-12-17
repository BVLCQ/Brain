module FornoPainel
  # A native local extension that loads, migrates and passes its smoke check (test only).
  class Engine < ::Rails::Engine
    isolate_namespace FornoPainel

    def self.register_points(ext)
    end

    def self.smoke_check
      ActiveRecord::Base.connection.table_exists?(:forno_painel_fornadas)
    end
  end
end
