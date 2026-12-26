# The Core's secrets bridge to the memory container (ADR-0004 §4, spec/11 R8). The memory provider that is on names
# the variables its container reads for the setup in force (MemoryProvider `environment`), and marks with a Secret
# where a slot's key goes: an extension never reads a secret. The Core puts in the key of each slot that runs in the
# setup's mode, from that slot's Credential, and writes the variables to a file only the owner can read (0600), in the
# data directory, just before the runtime starts or recreates the container.
#
# Only `HINDSIGHT_API_*` variables are written: a provider that names any other, or a value that would break the file
# (a line break or a control character), is refused before anything is written. Unrelated credentials (GitHub, the
# team hub…) are never read here. The runtime hands Compose the file's folder and path (`compose_arguments`), never a
# value, so no key is on a command line, and removes the file once the container is up. The Compose service reads the
# file whole into the container (`env_file:`), so every variable the provider names reaches it, not only those the
# Compose files have a `${…}` placeholder for.
class Memory::EnvFile
  FILE_NAME = "memory.env"
  NAME = /\AHINDSIGHT_API_[A-Z0-9_]+\z/

  Secret = Brain::Extensions::MemoryProvider::Secret

  def self.path
    Rails.root.join(ENV.fetch("BRAIN_DATA_DIR", "storage"), FILE_NAME)
  end

  attr_reader :path

  def initialize(setup: MemorySetup.current, provider: Memory.provider, path: self.class.path)
    @setup = setup
    @provider = provider
    @path = Pathname(path)
  end

  # The names the file holds, never their values.
  def names
    variables.keys
  end

  # Whether the container holds this slot's key: not the decider's, which Brain sends itself, nor one the mode does not run.
  def holds_key_of?(slot)
    declared.values.any? { it.is_a?(Secret) && it.slot == slot }
  end

  # Writes the file whole, or not at all, and answers its path.
  def write
    text = variables.map { |name, value| "#{name}=#{value}\n" }.join
    draft = path.sub_ext(".#{SecureRandom.hex(8)}")

    File.open(draft, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(text) }
    File.chmod(0o600, draft)
    File.rename(draft, path)
    path
  ensure
    FileUtils.rm_f(draft) if draft
  end

  def remove
    FileUtils.rm_f(path)
  end

  # What the runtime passes Compose: where the file is. The file's folder is the project directory, where the service's
  # `env_file: memory.env` is read from, so every variable goes into the container; `--env-file` fills the `${…}`
  # placeholders the Compose files keep from the same file, so `environment:`, which wins over `env_file:`, agrees.
  def compose_arguments
    [ "--project-directory", path.dirname.to_s, "--env-file", path.to_s ]
  end

  private
    def variables
      declared.each_with_object({}) do |(name, value), variables|
        name = name.to_s
        refuse(name) unless NAME.match?(name)

        value = value.is_a?(Secret) ? key_of(value.slot) : value
        if value.present?
          refuse(name) if value.to_s.match?(MemorySetup::CONTROL)
          variables[name] = value.to_s
        end
      end.sort.to_h
    end

    def declared
      provider = @provider&.attributes&.fetch(:provider)&.constantize
      provider.respond_to?(:environment) ? provider.environment(@setup.snapshot).to_h : {}
    end

    # A slot that does not run in this mode gets no key.
    def key_of(slot)
      Credential.find_by(key: MemorySetup.credential_key(slot))&.value if @setup.runs?(slot)
    end

    def refuse(name)
      raise Brain::Extensions::Refused.new(:memory_variable_invalid, field: "environment", extension: @provider.extension, name:)
    end
end
