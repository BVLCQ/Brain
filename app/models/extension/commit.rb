# The files of one folder of a public repository at one exact commit, asked for over git's own `https` protocol, through Outbound like
# everything else (P7-06, R2, ADR-0030 item 46). No `git` runs, here or by it: Brain asks for that commit alone, reads the answer in
# memory and takes out of it the texts of a package. So there is no checkout, hook, filter, submodule or link to follow, and no name of a
# stranger's reaches the disk before it is one of a package's own (Declarative::Files::LAYOUT).
#
# What comes back is what was asked for or nothing: every object goes by the digest of its own content, from the commit down, so an
# answer cut short, changed on the way or of another commit has no such commit in it.
class Extension::Commit
  PURPOSE = "extensions.package"
  HOSTS = %w[ github.com ].freeze

  # What it may take: bytes, and seconds for each wait and for all of it, the reading of what came too. A larger file than a package may have is not even sent.
  MAX_BYTES = 32.megabytes
  WAIT = 15
  WHOLE = 60

  Files = Brain::Extensions::Declarative::Files

  # With no folder known, how far down the repository's one package is looked for.
  DEPTH = 2
  MAX_HEAD_BYTES = 64.kilobytes

  # Of a repository that nobody pinned (Extension::Offer::Repository), both are known once the texts were read: the commit it is at, and the folder.
  attr_reader :sha, :subdir

  def initialize(repo:, sha: nil, subdir: nil, purpose: PURPOSE)
    @repo, @sha, @subdir, @purpose = repo, sha, subdir, purpose
  end

  # { "extension.yml" => text, … }, as they are in the commit, each a plain file of a package's layout. What they say is judged later.
  def texts
    @deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + WHOLE
    @sha ||= Wire.head(answer_to(Wire.asking_head, limit: MAX_HEAD_BYTES))
    @pack = Pack.new(Wire.pack(answer_to(Wire.asking(@sha))), deadline: @deadline)

    @texts = {}
    take(@subdir ? pinned_folder : found_folder)
    @texts
  rescue Pack::TooLarge, Outbound::TooLarge
    refuse :install_too_large
  rescue Pack::Overdue
    refuse :install_slow, seconds: WHOLE
  rescue Wire::Missing
    refuse_missing
  rescue Pack::Unreadable, Wire::Unreadable
    @sha ? refuse(:install_unreadable) : refuse_missing
  rescue Outbound::Overdue, *Outbound::NETWORK_ERRORS
    refuse :install_unreachable
  end

  private
    def answer_to(question, limit: MAX_BYTES)
      into = StringIO.new(+"".b)
      response = Outbound.request(@purpose, "#{@repo}.git/git-upload-pack", method: :post, body: question, payload_class: "none", headers: Wire::HEADERS, into:, limit:,
        deadline: @deadline, timeout: WAIT)
      refuse_missing unless response.code == "200"

      into.string
    end

    def pinned_folder
      @subdir.split("/").reduce(@pack.tree_of(@sha)) do |tree, part|
        entry = @pack.entries(tree).find { |mode, name, _| mode == Pack::FOLDER && name == part }
        entry ? entry.last : refuse(:install_folder)
      end
    end

    # The one folder that has a manifest, at the top or a little below. Each is looked at once, however many times the repository names it.
    def found_folder
      level, seen, packages = [ [ "", @pack.tree_of(@sha) ] ], Set.new, []
      (DEPTH + 1).times do
        level = level.select { |_, tree| seen.add?(tree) }.flat_map do |path, tree|
          raise Pack::Overdue if Process.clock_gettime(Process::CLOCK_MONOTONIC) > @deadline

          entries = @pack.entries(tree)
          next packages.push([ path, tree ]) && [] if entries.any? { |_, name, _| name == Brain::Extensions::Declarative::Package::MANIFEST }

          entries.filter_map { |mode, name, inner| [ [ path.presence, name ].compact.join("/"), inner ] if mode == Pack::FOLDER }
        end
      end
      refuse packages.none? ? :offer_none : :offer_many unless packages.one?

      @subdir, tree = packages.first
      tree
    end

    # Before the commit is known, it is the address that gave no repository.
    def refuse_missing = refuse(@sha ? :install_missing : :offer_no_repository)

    def take(tree, within = nil)
      @pack.entries(tree).each do |mode, name, sha|
        path = [ within, name ].compact.join("/")
        refuse :package_link, file: path if mode == Pack::LINK
        next take(sha, path) if mode == Pack::FOLDER && Files::FOLDERS.include?(path)

        refuse :package_stray, file: path unless mode == Pack::FILE && Files::LAYOUT.match?(path) && !@texts.key?(path)
        refuse :package_too_many, limit: Files::MAX_FILES if @texts.size == Files::MAX_FILES
        @texts[path] = @pack.blob(sha) || refuse(:package_file_too_big, file: path, limit: Files::LIMITS.fetch(path, Files::MAX_FILE_BYTES) / 1.kilobyte)
      end
    end

    def refuse(reason, **values)
      values[:file] = Brain::Extensions::Declarative.quote(values[:file].dup.force_encoding(Encoding::UTF_8).scrub("?")) if values.key?(:file)
      Brain::Extensions::Declarative.refuse(reason, **values)
    end
end
