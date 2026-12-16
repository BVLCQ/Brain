namespace :brain do
  namespace :install do
    # Runs before the app can boot, with no environment: the app's own secret_key_base lives in these credentials.
    desc "Make the instance's master.key and credentials in BRAIN_DATA_DIR, keeping any that work (ADR-0004; script/install)"
    task :credentials do
      require_relative "../brain/instance_credentials"

      data_dir = ENV["BRAIN_DATA_DIR"].to_s
      abort "BRAIN_DATA_DIR is not set: the credentials belong in the data directory." if data_dir.empty?

      begin
        puts Brain::InstanceCredentials.new(data_dir).ensure!
      rescue ActiveSupport::EncryptedConfiguration::InvalidContentError
        # Credentials the key opens but that do not parse are kept, never replaced: the last line is the failure card's.
        abort "O arquivo de credenciais (#{Brain::InstanceCredentials::CONTENT_FILE}) abre com a chave, mas o conteúdo dele " \
          "está corrompido. Nada foi apagado; ele continua em #{data_dir}."
      end
    end

    # Runs with the Brain stopped and before db:prepare, with no environment, so no database is open while it moves.
    desc "Move the SQLite files a Brain kept at BRAIN_DATA_DIR's root into its storage/ folder (spec/01 §3; script/install)"
    task :storage do
      require_relative "../brain/storage_location"

      data_dir = ENV["BRAIN_DATA_DIR"].to_s
      abort "BRAIN_DATA_DIR is not set: the databases belong in the data directory." if data_dir.empty?

      # Each set is named before it moves and the line is flushed at once: if a rename is refused midway, the installer
      # still reads which sets to give back (issue #253).
      $stdout.sync = true
      begin
        report = Brain::StorageLocation.new(data_dir).relocate! { puts "moving: #{it}" }
      rescue Brain::StorageLocation::Stray => error
        abort error.message
      rescue SystemCallError => error
        abort "Não consegui mover o banco de dados para #{File.join(data_dir, Brain::StorageLocation::DIRECTORY)}: #{error.message}. " \
          "Nada foi apagado; o instalador devolve à pasta de dados o que já tinha movido."
      end
      puts report.moved.any? ? "moved: #{report.moved.join(" ")}" : "in place"
      puts "both: #{report.conflicts.join(" ")}" if report.conflicts.any?
    end

    # The installer's undo of the move above, when a later step fails and the version that ran stays current: the
    # sets named in BRAIN_STORAGE_SETS go back to the data folder's root, by a rename.
    desc "Give the SQLite sets named in BRAIN_STORAGE_SETS back to BRAIN_DATA_DIR's root (script/install, after a failed step)"
    task :storage_back do
      require_relative "../brain/storage_location"

      data_dir = ENV["BRAIN_DATA_DIR"].to_s
      abort "BRAIN_DATA_DIR is not set: the databases belong in the data directory." if data_dir.empty?

      names = ENV["BRAIN_STORAGE_SETS"].to_s.split
      back = Brain::StorageLocation.new(data_dir).move_back!(names)
      puts "back: #{back.join(" ")}" if back.any?
      left = names - back
      abort "Não consegui devolver à pasta de dados: #{left.join(", ")}. Os arquivos continuam em #{File.join(data_dir, Brain::StorageLocation::DIRECTORY)}." if left.any?
    end
  end
end
