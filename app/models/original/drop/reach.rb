# What a drop never takes, copied or moved (E-16, P3-12), asked of every path the owner typed and of every folder and file
# the walk meets, always by the real path (through every link, in the name's own case).
#
# The places are the ones Brain never reads as a repository (Repository.forbidden_reason: the disk's root, the home
# folder, the system's folders, the home's private ones, Brain's own folders and any folder that holds them), with the
# rest of what is Brain's: its data folder, its files, its databases and its keys. To them a drop adds what holds secrets
# wherever it lies: a hidden file or folder (`.git`, `.env`, `.ssh`), a key or credentials file by its name, and a file
# that opens as a private key (in its first 64 KB, since the plan does not read whole files). An agent relaying the owner
# reads what a drop brings, so a key that could be dropped could be read. And it never takes a file that a move or an undo
# is at work on, or left halfway, under a name of Brain's (Original::MoveLeftover): one may hold half a file.
class Original::Drop::Reach
  SECRET_NAME = /\A(?:
    master\.key | .*\.yml\.enc |
    id_(?:rsa|dsa|ecdsa|ed25519)(?:_sk)? |
    (?:.*\.)?env(?:\..*)? |
    (?:credentials?|(?:client[-_]?)?secrets?|service[-_]?account|(?:access[-_]?|refresh[-_]?|auth[-_]?)?tokens?|credenciais)(?:[-_. (\d].*)?\.(?:json|ya?ml|toml|ini) |
    (?:.*[-_. ])?access[-_ ]?keys?.*\.csv | (?:.*[-_. ])?kubeconfig(?:\..*)? |
    .*\.(?:pem|p12|pfx|ppk|jks|keystore|kdbx?|keychain(?:-db)?|ovpn)
  )\z/xim
  # Names of keys with no ending, which a path tells by the folder they are in.
  PLACED_SECRET_NAME = /\A(?:credentials|token|secret_key_base)\z/i
  SECRET_BYTES = /-----BEGIN [A-Z0-9 ]*PRIVATE KEY(?: BLOCK)?-----|PuTTY-User-Key-File|AGE-SECRET-KEY-1/n
  # A `.key` is a key, unless it is a Keynote presentation, which is a zip.
  KEY_NAME = /\.key\z/i
  KEYNOTE_BYTES = "PK".b.freeze
  HEAD = 64.kilobytes

  def initialize
    @home = real(Dir.home)
    @databases = Health::Machine.new.databases.values.map { real(it) }
    @own = own.map { real(it) }.uniq
    @own_files = own_files.to_set
  end

  # Why a drop takes nothing from this path (`:root`, `:home`, `:brain`, `:private`, `:hidden`, `:secret` or `:moving`),
  # or nil. A backslash is a letter of a name here, never Windows' separator, so a name cannot climb out of its folder
  # with it.
  def reason(path)
    path = path.to_s.tr("\\", "_")

    Repository.forbidden_reason(path, home: @home, own: @own) || (:hidden if path.split("/").any? { it.start_with?(".") }) ||
      name_reason(File.basename(path))
  end

  # The same of a file his browser sent (Original::Drop::Received), of which there is only the name: besides what every name is asked, one
  # that a path is refused for by its folder (`~/.aws/credentials`, Brain's databases and the files SQLite keeps beside them).
  def sent_reason(name)
    name_reason(name) || (:secret if PLACED_SECRET_NAME.match?(name)) || (:brain if database_name?(name))
  end

  # What a name says by itself.
  def name_reason(name)
    if name.start_with?(".") then :hidden
    elsif SECRET_NAME.match?(name) then :secret
    elsif Original::MoveLeftover.name?(name) then :moving
    end
  end

  # Whether a file is one of Brain's databases or keys under another name (a hard link has no other sign). Asked of a
  # file's stat, before anything opens it.
  def own_file?(entry)
    @own_files.include?([ entry.dev, entry.ino ])
  end

  # Whether a file's first bytes, or its name with them, say it is a key, in UTF-16 too.
  def secret_bytes?(name, head)
    SECRET_BYTES.match?(head.delete("\0")) || (KEY_NAME.match?(name) && !head.start_with?(KEYNOTE_BYTES))
  end

  private
    def database_name?(name)
      @databases.any? { |database| "#{name}-".downcase.start_with?("#{database.basename}-".downcase) }
    end

    def own
      config = Rails.application.config.credentials

      [ *Repository.own_folders, Health::Machine.new.data_dir, ActiveStorage::Blob.service.root, config.key_path, config.content_path, *@databases ].compact
    end

    # Every database and key in the places Brain keeps them, by what a hard link shares with them; SQLite keeps a
    # database's other files beside it, under its name and an ending. It only asks for each one's stat: a live database's
    # file is never opened, not even to look at it (ADR-0001, apps/brain #89).
    def own_files
      nearby = @own.select(&:directory?).flat_map { it.glob([ "*", "{storage,config}/*", "config/credentials/*" ]) }
      beside = @databases.flat_map { |database| database.dirname.glob("*").select { it.basename.to_s.start_with?("#{database.basename}-") } }

      [ *@own, *nearby, *beside ].uniq.filter_map { |path| File.stat(path).then { [ it.dev, it.ino ] if it.file? } if path.exist? }
    end

    def real(path)
      Pathname(path).expand_path.then { it.exist? ? it.realpath : it }
    end
end
