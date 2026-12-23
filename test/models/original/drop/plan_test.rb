require "test_helper"

# What a drop takes and what it never does (P3-12c): one path per file, worked out once, and one list of refusals for the
# copy and the move, asked of every path typed and every file walked, by the real path and in any case.
class Original::Drop::PlanTest < ActiveSupport::TestCase
  include DropFixtures

  setup { @folder = drop_folder }

  # --- one path per file ----------------------------------------------------------------------------------------------

  test "refuses a path that is not whole, in the owner's words" do
    file = drop_file(@folder.join("nota.md"))

    [ "nota.md", "./nota.md", "~/nota.md", "#{@folder}/../#{@folder.basename}/nota.md", "#{@folder}/./nota.md", "#{file}\0", "\xFF/nota.md", " #{file}" ].each do |path|
      error = assert_raises(Brain::Error::Validation, path.inspect) { plan(path) }
      assert_match "não é um caminho inteiro; escreva desde a raiz do disco", error.message
    end
  end

  # The reviewer's `casa/link/../nota.md`: the system reads the link's folder's parent, a reader the folder of the link.
  test "never takes a path that means one file to the system and another to a reader" do
    drop_file(@folder.join("casa/nota.md"), "a de casa")
    drop_file(@folder.join("outro/nota.md"), "a de outro")
    drop_file(@folder.join("outro/pasta/dentro.md"))
    File.symlink(@folder.join("outro/pasta"), @folder.join("casa/link"))

    assert_raises(Brain::Error::Validation) { drop("#{@folder}/casa/link/../nota.md", move: true) }

    assert_equal [ "a de casa", "a de outro" ], [ @folder.join("casa/nota.md").read, @folder.join("outro/nota.md").read ]
  end

  test "looks at a link as itself, however many slashes come after it" do
    drop_file(@folder.join("pasta/nota.md"))
    File.symlink(@folder.join("pasta"), @folder.join("link"))

    [ "", "/", "//" ].each do |slashes|
      found = plan("#{@folder}/link#{slashes}")
      assert_empty found.files
      assert_equal [ "#{@folder}/link" ], found.skipped
    end
  end

  test "keeps the spaces of a name, and drops only a blank line" do
    spaced, plain = drop_file("#{@folder}/nota.md ", "com espaço"), drop_file(@folder.join("nota.md"), "sem espaço")

    result = drop("", "  ", "\u0085", spaced, move: true)

    assert_equal [ spaced.to_s ], result.captured.map(&:source)
    assert_not spaced.exist?
    assert plain.exist?, "the file beside it, whose name has no space, stays"
  end

  test "takes a file once, by its real path, however it is typed" do
    file = drop_file(@folder.join("pasta/Nota.md"))
    File.symlink(@folder.join("pasta"), @folder.join("atalho"))
    typed = [ file, @folder.join("pasta"), "#{@folder}//pasta/Nota.md", @folder.join("atalho/Nota.md"), file.to_s.delete_prefix("/private") ]
    typed << @folder.join("PASTA/nota.md") if @folder.join("PASTA").exist?

    assert_equal [ file.to_s ], plan(*typed).files.map(&:path)
  end

  test "knows, for a move, which files their disk could not take back, and the disk each is on" do
    file = drop_file(@folder.join("nota.md"))
    drop_file(@folder.join("chave.txt"), "-----BEGIN #{"PRIVATE"} KEY-----")

    on_a_stick do
      found = acting_as(:owner) { Original::Drop::Plan.new([ @folder.to_s ], move: true) }
      assert_equal [ [ file.to_s ], [ file.to_s ] ], [ found.one_way, found.volumes.keys ]
      assert_equal "PENDRIVE", found.volumes[file.to_s].name
      assert_equal [ [], {} ], [ plan(@folder).one_way, plan(@folder).volumes ], "a copy takes nothing away"
    end
    assert_empty Original::Drop::Plan.new([ @folder.to_s ], move: true).one_way
  end

  test "names what is not a file: a pipe, a socket, a link, in a folder or typed" do
    File.mkfifo(@folder.join("cano"))
    UNIXServer.new(@folder.join("tomada").to_s).close
    File.symlink("nada", @folder.join("perdido"))

    found = plan(@folder, @folder.join("cano"), @folder.join("tomada"))

    assert_empty found.files
    assert_equal %w[ cano perdido tomada ].map { @folder.join(it).to_s }, found.skipped.sort
  end

  test "names an unreadable file and an unreadable folder, and takes the rest" do
    good = drop_file(@folder.join("boa.md"))
    closed = drop_file(@folder.join("fechada.md"), mode: 0o000)
    drop_file(@folder.join("trancada/dentro.md"))
    @folder.join("trancada").chmod(0o000)
    skip "root reads every file" if closed.readable?

    result = drop(@folder, @folder.join("trancada/dentro.md"), move: true)

    assert_equal [ good.to_s ], result.captured.map(&:source)
    assert_equal [ closed, @folder.join("trancada"), @folder.join("trancada/dentro.md") ].map(&:to_s).sort, result.failed.sort
    assert closed.exist?
  end

  test "says a file gone between the look and the copy was not brought, and takes the rest" do
    gone, kept = drop_file(@folder.join("a.md")), drop_file(@folder.join("b.md"))

    result = acting_as(:owner) do
      Original::Drop.new(paths: [ @folder.to_s ], move: true).tap { gone.delete }.record
    end

    assert_equal [ [ kept.to_s ], [ gone.to_s ] ], [ result.captured.map(&:source), result.failed ]
  end

  # --- the bounds -----------------------------------------------------------------------------------------------------

  test "takes fifty files and refuses fifty-one" do
    50.times { drop_file(@folder.join("arquivo-#{it}.txt")) }
    assert_equal 50, plan(@folder).files.size

    drop_file(@folder.join("mais-um.txt"))
    assert_match "são mais de 50 arquivos de uma vez", assert_raises(Brain::Error::Validation) { plan(@folder) }.message
  end

  test "refuses more than 1 GB at once, in words, reading none of it" do
    File.open(@folder.join("video.mov"), "wb") { it.truncate(Original::Drop::Plan::MAX_BYTES) }
    assert_equal 1, plan(@folder).files.size

    drop_file(@folder.join("um.txt"), "1")
    assert_match "passam de 1 GB de uma vez", assert_raises(Brain::Error::Validation) { plan(@folder) }.message
  end

  test "stops at a folder of too many names, whatever they are" do
    (Original::Drop::Plan::MAX_NAMES + 1).times { @folder.join("p#{it}").mkdir }

    assert_match "têm mais de 2000 nomes", assert_raises(Brain::Error::Validation) { plan(@folder) }.message
  end

  # --- the list of refusals -------------------------------------------------------------------------------------------

  # Both commands ask the same plan, so each refusal is tried through both.
  def assert_refused(path, why)
    assert path.to_s.start_with?(@folder.to_s), "only a synthetic file is ever dropped: a refusal that fails would take it"
    [ false, true ].each do |move|
      error = assert_raises(Brain::Error::Validation, "#{path} (move: #{move})") { drop(path, move:) }
      assert_match why, error.message
      assert_equal "paths", error.details[:field]
    end
  end

  # A real place of this machine is only ever asked of the plan, which writes and takes nothing.
  def assert_never_planned(path, why)
    assert_match why, assert_raises(Brain::Error::Validation, path.to_s) { plan(path) }.message
  end

  test "refuses Brain's data folder, what is in it, what holds it, and its files, databases and keys, through links and in any case" do
    data = @folder.join("casa/Dados do Brain")
    files = %w[ storage/production.sqlite3 storage/production.sqlite3-wal master.key files/2026/12/documents/ata.md ].map { drop_file(data.join(it)) }
    File.symlink(data, @folder.join("atalho"))

    with_data_dir(data) do
      [ data, @folder.join("casa"), @folder, data.join("storage"), *files ].each { assert_refused it, /é do próprio Brain, ou uma pasta que o contém/ }
      assert_refused @folder.join("atalho/storage/production.sqlite3"), /é do próprio Brain/
      assert_refused @folder.join("CASA/dados do brain/STORAGE"), /é do próprio Brain/
    end
    assert files.all?(&:exist?)
  end

  test "refuses the originals' folder wherever it is, and the checkout with the databases of this environment" do
    root = Pathname(ActiveStorage::Blob.service.root)
    elsewhere = @folder.join("originais").tap(&:mkpath)

    ActiveStorage::Blob.service.root = elsewhere.to_s
    assert_refused elsewhere, /é do próprio Brain/
    assert_refused @folder, /é do próprio Brain/
    assert_refused drop_file(elsewhere.join("2026/12/ata.md")), /é do próprio Brain/
    ActiveStorage::Blob.service.root = root.to_s

    [ Rails.root, Rails.root.join("config"), Rails.root.dirname, Health::Machine.new.databases.fetch("primary") ].each { assert_never_planned it, /é do próprio Brain/ }
  ensure
    ActiveStorage::Blob.service.root = root.to_s
  end

  test "refuses the disk, the home folder, the system's folders and the home's private ones" do
    home = @folder.join("Casa").tap(&:mkpath)
    drop_file(home.join("Library/Keychains/login.keychain-db"))

    assert_never_planned "/", /é o disco inteiro/
    assert_never_planned "/etc/hosts", /fica numa pasta do sistema ou de configurações/
    assert_never_planned "/ETC/hosts", /fica numa pasta do sistema/ if File.exist?("/ETC/hosts")
    with_home(home) do
      assert_refused home, /é a sua pasta pessoal inteira/
      assert_refused home.join("Library"), /fica numa pasta do sistema ou de configurações/
      assert_refused home.join("library/Keychains"), /fica numa pasta do sistema/
    end
  end

  test "refuses a hidden file and whatever is in a hidden folder, through a link too" do
    [ ".env", ".env.production", ".git/config", ".ssh/config", ".SSH/known_hosts", ".oculto" ].each do |name|
      assert_refused drop_file(@folder.join(name)), /é oculto, ou fica numa pasta oculta/
    end
    File.symlink(@folder.join(".ssh"), @folder.join("chaves"))
    assert_refused @folder.join("chaves/config"), /é oculto, ou fica numa pasta oculta/
  end

  test "refuses a key or a credentials file by its name in any case, and by its first bytes under any name" do
    %w[ master.key MASTER.KEY id_rsa ID_ED25519 credentials.yml.enc producao.env servidor.pem cofre.kdbx credentials.json certificado.p12
      kubeconfig prod-kubeconfig.yaml accessKeys.csv maria_accessKeys.csv token.json client_secret_0123.apps.json service_account.json
      credenciais.json Credentials\ (1).json ].each do |name|
      assert_refused drop_file(@folder.join("chaves/#{name}")), /é um arquivo de chave ou de credencial/
    end
    assert_refused drop_file(@folder.join("receita.txt"), "\n-----BEGIN OPENSSH #{"PRIVATE"} KEY-----\nb3BlbnNza\n"), /é um arquivo de chave/
    assert_refused drop_file(@folder.join("brain.key"), "0123456789abcdef"), /é um arquivo de chave/
    key = "-----BEGIN #{"PRIVATE"} KEY-----"
    assert_refused drop_file(@folder.join("depois.txt"), "#{"linha\n" * 2_000}#{key}"), /é um arquivo de chave/
    assert_refused drop_file(@folder.join("windows.txt")).tap { it.binwrite("\uFEFF#{key}".encode("UTF-16LE")) }, /é um arquivo de chave/
    %w[ tokenizer.json secretaria.json tokens-de-design.md chaves-de-acesso.csv ].each { assert_equal 1, plan(drop_file(@folder.join("bom/#{it}"))).files.size, it }
    assert_equal 1, plan(drop_file(@folder.join("apresentação.key"), "PK\x03\x04 uma apresentação do Keynote")).files.size
  end

  test "refuses one of Brain's own databases or keys under another name" do
    data = @folder.join("Dados do Brain")
    own = %w[ storage/production.sqlite3 master.key ].map { drop_file(data.join(it)) }
    links = own.each_with_index.map { |file, n| @folder.join("solto/nota-#{n}.md").tap { |to| to.dirname.mkpath && File.link(file, to) } }

    with_data_dir(data) do
      links.each { assert_refused it, /é do próprio Brain/ }
      found = plan(@folder.join("solto"))
      assert_equal [ [], links.map(&:to_s) ], [ found.files, found.withheld ]
    end
  end

  # Closing any descriptor of a live database's file drops SQLite's locks on it, and committed rows are lost (#89).
  test "refuses Brain's live database without opening it, and knows it by any name" do
    database = Pathname(ApplicationRecord.connection_db_config.database).expand_path(Rails.root).realpath

    opened = opened_paths { assert_never_planned database, /é do próprio Brain/ }

    assert_not_includes opened, database.to_s
    assert Original::Drop::Reach.new.own_file?(File.stat(database)), "by its place on the disk, which a hard link shares"
  end

  test "refuses a hard link to a live database, and any of its files, without opening one" do
    with_live_database do |database|
      files = database.dirname.children
      assert_equal 3, files.size, "SQLite keeps two more beside a database that is open"
      links = files.each_with_index.map { |file, n| @folder.join("solto/receitas-#{n}.md").tap { |to| to.dirname.mkpath && File.link(file, to) } }
      drop_file(@folder.join("solto/nota.md"))

      opened = opened_paths do
        [ false, true ].each do |move|
          links.each { |link| assert_match "é do próprio Brain", assert_raises(Brain::Error::Validation) { Original::Drop::Plan.new([ link.to_s ], move:) }.message }
          assert_equal links.map(&:to_s), Original::Drop::Plan.new([ @folder.join("solto").to_s ], move:).withheld
        end
      end

      assert_includes opened, @folder.join("solto/nota.md").to_s, "what it opens is seen"
      assert_empty opened & [ *files, *links ].map(&:to_s)
    end
  end

  test "opens nothing when the file the plan saw is another by then" do
    file = drop_file(@folder.join("nota.md"))
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ file.to_s ], move: true) }
    File.rename(drop_file(@folder.join("outra.md"), "outra coisa"), file)

    opened = opened_paths { acting_as(:owner) { dropping.record } }

    assert_equal [ [ file.to_s ], false ], [ dropping.failed, opened.include?(file.to_s) ]
  end

  test "refuses a database's other files by its name, wherever it is" do
    database = @folder.join("banco/brain.sqlite3")
    beside = drop_file("#{database}-journal")
    machine = Health::Machine.instance_method(:databases)
    Health::Machine.define_method(:databases) { { "primary" => database } }

    assert_refused beside, /é do próprio Brain/
    assert_refused @folder.join("BANCO/brain.sqlite3-JOURNAL"), /é do próprio Brain/ if @folder.join("BANCO").exist?
    link = @folder.join("solto.md").tap { File.link(beside, it) }
    assert_refused link, /é do próprio Brain/
  ensure
    Health::Machine.define_method(:databases, machine)
  end

  test "leaves out of a folder what it would refuse by name, and names it" do
    kept = drop_file(@folder.join("projeto/contrato.md"))
    key = drop_file(@folder.join("projeto/master.key"), "0123456789abcdef")
    pem = drop_file(@folder.join("projeto/notas.txt"), "-----BEGIN RSA #{"PRIVATE"} KEY-----")
    drop_file(@folder.join("projeto/.env"))
    drop_file(@folder.join("projeto/.git/config"))

    result = drop(@folder.join("projeto"), move: true)

    assert_equal [ [ kept.to_s ], [ key.to_s, pem.to_s ], 2 ], [ result.captured.map(&:source), result.withheld.sort, result.hidden ]
    assert [ key, pem ].all?(&:exist?)
  end

  test "never walks into the home folder, or a private one, from a folder above it" do
    home = @folder.join("casas/dono")
    secret = drop_file(home.join("Documentos/diário.md"))

    with_home(home) do
      found = plan(@folder.join("casas"))
      assert_empty found.files
      assert_equal [ home.to_s ], found.withheld
    end
    assert secret.exist?
  end

  test "reads a backslash as a letter of a name, never as a way out of a folder" do
    home = @folder.join("Casa").tap(&:mkpath)
    file = drop_file("#{home}/Library/x\\..\\..\\..\\solto.md")

    with_home(home) { assert_refused file, /fica numa pasta do sistema/ }
  end

  test "asks who is dropping before it looks at anything" do
    absent = @folder.join("ausente.md")

    assert_raises(Brain::Error::GateRequired) { drop(absent, as: :agent) }
    assert_raises(Brain::Error::ForbiddenPresence) { drop(absent, as: :unattended) }
    assert_equal [ absent.to_s ], drop(absent, as: :relay).missing
  end

  test "writes out the letters of a name that hide or draw another line" do
    assert_equal "a\\u000Aleva b\\u202Efdp.\\u2028c\\u0085 é", Original::Drop.shown("a\nleva b\u202Efdp.\u2028c\u0085 é")
  end

  private
    def plan(*paths)
      Original::Drop::Plan.new(paths.map(&:to_s))
    end

    def with_data_dir(folder)
      before, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], folder.to_s
      yield
    ensure
      before ? ENV["BRAIN_DATA_DIR"] = before : ENV.delete("BRAIN_DATA_DIR")
    end

    def with_home(folder)
      before, ENV["HOME"] = ENV["HOME"], folder.to_s
      yield
    ensure
      ENV["HOME"] = before
    end
end
