# Where a connected agent's token lives (F-09, spec/07 §6): a file only the owner reads (0600, in a 0700 folder) beside
# the CLI's own config, one per harness. The agent's MCP registration names this file, and `brain mcp --token-file`
# reads it, so the token is never written into an agent's config, which an agent or a dotfiles folder may sync to a
# cloud. Desconectar removes it, along with revoking the token.
class Harness::TokenFile
  FOLDER = %w[ .config brain agents ].freeze
  # A token is one line of printable ASCII (Brain::Cli::Credentials::TOKEN), of the length Brain issues.
  TOKEN = /\A[\x21-\x7E]{20,512}\z/
  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  SLUG_MAX = 40

  def self.folder(home)
    home.join(*FOLDER)
  end

  def initialize(slug:, home:)
    raise Harness::Refused.new(:unknown_agent) unless slug.to_s.length <= SLUG_MAX && SLUG.match?(slug.to_s)

    @slug, @home = slug.to_s, home
  end

  def path
    File.join(self.class.folder(@home), "#{@slug}.token")
  end

  # The token in it, or nil when there is no file.
  def token = @home.read(path)&.strip

  # Replaces whatever token the file held: each Conectar issues a new one. The `agents` folder is Brain's own, so it is
  # closed to 0700 however it was found.
  def write(token)
    raise Harness::Refused.new(:token) unless TOKEN.match?(token.to_s)

    @home.write(path, "#{token}\n", was: @home.read(path), mode: 0o600)
    @home.close_folder(self.class.folder(@home))
  end

  # The file, then Brain's own `agents` folder once it is empty; never the folders above it, which the owner may have
  # had before Brain.
  def remove
    @home.delete(path, was: @home.read(path))
    @home.delete_empty_folder(self.class.folder(@home))
  end

  # :present, :missing, or :open when someone other than the owner may read it (the CLI refuses such a file).
  def state
    if @home.read(path).nil?
      :missing
    elsif @home.mode(path) & 0o077 != 0
      :open
    else
      :present
    end
  end
end
