# Where a connected agent's token lives (F-09, spec/07 §6): a file only the owner reads (0600, in a 0700 folder) beside
# the CLI's own config, one per harness. The agent's MCP registration names this file, and `brain mcp --token-file`
# reads it, so the token is never written into an agent's config, which an agent or a dotfiles folder may sync to a
# cloud. Desconectar removes it, along with revoking the token.
#
# Beside it, the mark says which Brain of this computer put the token there, by its data folder: a restored or copied Brain knows the
# same tokens, and only the folder is not the same (ADR-0016 item 26). It names the token by its digest, so a token put there by one
# that writes no mark leaves the old mark saying nothing.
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

  def mark_path = path.sub(/token\z/, "brain")

  # The token in it, or nil when there is no file.
  def token = @home.read(path)&.strip

  # Replaces whatever token the file held: each Conectar issues a new one. The `agents` folder is Brain's own, so it is
  # closed to 0700 however it was found.
  def write(token)
    raise Harness::Refused.new(:token) unless TOKEN.match?(token.to_s)

    @home.write(path, "#{token}\n", was: @home.read(path), mode: 0o600)
    @home.close_folder(self.class.folder(@home))
  end

  # Written before the token it is of: a cut between the two leaves a mark of no token, never a token with another's mark.
  def sign(token, data_dir:)
    @home.write(mark_path, JSON.generate("token" => digest(token), "data_dir" => real(data_dir)), was: @home.read(mark_path), mode: 0o600)
  end

  # The data folder of the Brain that put there the token of now, or nil when nothing says it.
  def signed_by
    mark = JSON.parse(@home.read(mark_path).to_s)
    mark["data_dir"].presence if mark.is_a?(Hash) && mark["data_dir"].is_a?(String) && mark["token"] == digest(token)
  rescue JSON::ParserError
    nil
  end

  # The file and its mark, then Brain's own `agents` folder once it is empty; never the folders above it, which the owner may have
  # had before Brain.
  def remove
    @home.delete(path, was: @home.read(path))
    @home.delete(mark_path, was: @home.read(mark_path))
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

  private
    def digest(token) = Digest::SHA256.hexdigest(token.to_s)

    def real(folder)
      File.realpath(folder)
    rescue SystemCallError
      File.expand_path(folder)
    end
end
