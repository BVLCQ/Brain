# Configurações › Backup as each of its controllers draws it (its settings, "Restaurar…" and "Voltar para a anterior").
module BackupPage
  private
    def load_backup
      @settings_now, @standing, @run = Backup::Settings.current, Backup::Standing.new, Backup.last_run
      @restore = Backup::Restore::Told.new
    end
end
