require "support/package_fixtures"
require "support/served_repository"

# The public catalog and what it points at, in tests (P7-06): the bakery's orders in a repository of a stranger, admitted by the catalog at
# one commit. What is admitted is written apart from the packages' folder, which starts empty.
module StoreFixtures
  extend ActiveSupport::Concern
  include PackageFixtures, ServedRepository

  LIST = "https://raw.githubusercontent.com/BVLCQ/brain-extensions/main/removed.yaml"
  INDEX = "https://raw.githubusercontent.com/BVLCQ/brain-extensions/index/index.json"

  # The entry the catalog makes of what `write` writes (a package's folder), as `facts` of brain-extensions' lib/catalog/package.rb.
  def admit(name = "pedidos_demo", repo: ServedRepository::REPO, subdir: "extensao", **changes)
    folder = away { block_given? ? yield : write_records(name) }
    sha = commit_package(folder, repo:, subdir:)
    serve(repo)
    texts = folder.glob("**/*").select(&:file?).to_h { [ it.relative_path_from(folder).to_s, it.binread.force_encoding(Encoding::UTF_8) ] }
    manifest = YAML.load(texts.fetch("extension.yml"))
    FileUtils.rm_rf(folder)

    @index ||= {}
    @index[name] = { "name" => name, "version" => manifest["version"], "sha" => sha, "digest" => Brain::Extensions::Declarative::Package.digest_of(texts), "repo" => repo, "subdir" => subdir,
      "category" => manifest.fetch("category", "other"), "title" => manifest["title"], "summary" => manifest["summary"], "requires_brain" => manifest["requires_brain"],
      "asks" => { "reads" => manifest.fetch("reads", []), "hosts" => manifest.fetch("egress", []), "credential" => [ manifest["credential"] ].compact, "routines" => manifest.fetch("routines", []).map { it["name"] },
        "requires" => manifest.fetch("requires", {}).keys, "requires_capability" => [], "skills" => texts.keys.filter_map { it[%r{\Amcp/prompts/(\w+)\.md\z}, 1] }.sort } }.merge(changes.stringify_keys)
    catalog_answers
    @index[name]
  end

  def catalog_answers(removed: {}, entries: (@index || {}).values)
    stub_request(:get, LIST).to_return(body: { "format" => 1, "removed" => removed.map { |name, reason| { "name" => name, "reason" => reason } } }.to_yaml)
    stub_request(:get, INDEX).to_return(body: { "format" => 1, "entries" => entries }.to_json)
  end

  # The store, with nothing installed.
  def in_store
    with_packages { yield }
  ensure
    FileUtils.rm_rf([ arriving, kept, offered ])
  end

  def kept = @packages.dirname.join("#{@packages.basename}-set-aside")
  def arriving = @packages.dirname.join("#{@packages.basename}-arriving")
  def offered = @packages.dirname.join("#{@packages.basename}-offered")

  # His press on the dialog that showed `entry`.
  def install(entry, who: :owner, **)
    acting_as(who) { Extension::Installation.new(entry["name"], shown: shown(entry), **).call }
  end

  # What that dialog has back now, with what it says is kept under the name.
  def shown(entry) = Extension::Installation.shown(Extension::Catalog::Index.fingerprint(entry), Extension::Kept.of(entry["name"], Extension::Installable::CATALOG))

  # A file of his in the package's folder, as he would leave one there.
  def leave_a_note(name = "pedidos_demo") = @packages.join(name, "anotacoes.txt").write("ligar para o contador")

  private
    # The same helpers, in a folder no start reads.
    def away
      here, @packages = @packages, Pathname(Dir.mktmpdir("admitidas-demo", @repositories))
      yield
    ensure
      @packages = here
    end
end
