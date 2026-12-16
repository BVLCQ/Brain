# frozen_string_literal: true

require "active_support"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/hash/keys"
require "active_support/encrypted_configuration"
require "fileutils"
require "securerandom"
require "yaml"

module Brain
  # An installed Brain's own master.key and credentials, in its data directory and never in the release (ADR-0004,
  # spec/08 §2 step 4). The installer calls #ensure! on every run, so a second run keeps what works:
  #
  # - neither file: a new key and new credentials (:created);
  # - a key without credentials: credentials under that key (:created);
  # - both, readable: kept, and any secret a newer Brain expects is added (:kept, :completed);
  # - credentials the key cannot open, or no key for them: both moved aside with a timestamp, never deleted, and new
  #   ones made, so the app boots; the owner re-enters provider keys, as ADR-0004 says (:replaced).
  #
  # The credentials hold the app's secret_key_base and the Active Record encryption keys that `Credential` rows use.
  class InstanceCredentials
    KEY_FILE = "master.key"
    CONTENT_FILE = "credentials.yml.enc"
    ENCRYPTION_KEYS = %w[ primary_key deterministic_key key_derivation_salt ].freeze

    attr_reader :data_dir

    def initialize(data_dir, clock: -> { Time.now.utc })
      @data_dir = Pathname(data_dir)
      @clock = clock
    end

    def key_path = data_dir.join(KEY_FILE)
    def content_path = data_dir.join(CONTENT_FILE)

    def ensure!
      FileUtils.mkdir_p(data_dir)

      if content_path.exist? && (existing = readable_secrets)
        complete(existing)
      elsif content_path.exist?
        set_aside
        create
        :replaced
      else
        create
        :created
      end
    end

    private
      # Read the way Rails reads them, so anything the app accepts is kept. Only a key that cannot open them makes them
      # unreadable; credentials that open but do not parse stop the install instead of being replaced.
      def readable_secrets
        return unless key_path.exist?

        encrypted.config.deep_stringify_keys
      rescue ActiveSupport::MessageEncryptor::InvalidMessage, ActiveSupport::EncryptedFile::InvalidKeyLengthError
        nil
      end

      def complete(secrets)
        completed = fill(secrets)
        return :kept if completed == secrets

        write(completed)
        :completed
      end

      def create
        write_key unless key_path.exist?
        write(fill({}))
      end

      def fill(secrets)
        encryption = secrets.fetch("active_record_encryption", nil)
        encryption = {} unless encryption.is_a?(Hash)

        secrets.merge(
          "secret_key_base" => secrets["secret_key_base"].presence || SecureRandom.hex(64),
          "active_record_encryption" => ENCRYPTION_KEYS.to_h { [ it, encryption[it].presence || SecureRandom.alphanumeric(32) ] }
        )
      end

      def write_key
        draft = key_path.sub_ext(".#{SecureRandom.hex(8)}")
        File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(ActiveSupport::EncryptedFile.generate_key) }
        File.rename(draft, key_path)
      end

      def write(secrets)
        encrypted.write(secrets.to_yaml)
        File.chmod(0o600, content_path)
      end

      def set_aside
        stamp = @clock.call.strftime("%Y%m%d%H%M%S")
        [ content_path, key_path ].select(&:exist?).each { File.rename(it, "#{it}.unreadable-#{stamp}") }
      end

      def encrypted
        ActiveSupport::EncryptedConfiguration.new(config_path: content_path, key_path: key_path, env_key: "RAILS_MASTER_KEY", raise_if_missing_key: true)
      end
  end
end
