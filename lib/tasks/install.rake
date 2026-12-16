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
  end
end
