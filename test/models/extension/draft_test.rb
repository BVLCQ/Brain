require "test_helper"
require "support/draft_fixtures"

# A draft of his agent's (P7-06d, P7-06f, ADR-0030 items 63 to 65 and 75): where it is, what its files say now, and what only he does with it.
class Extension::DraftTest < ActiveSupport::TestCase
  include DraftFixtures

  test "finds a draft by its name in the one folder there is, and never by a path, a link or another's folder" do
    with_drafts do
      assert_empty Extension::Draft.all
      assert_nil Extension::Draft.find("pedidos_demo")

      draft
      outside = @packages.join("fora_demo").tap(&:mkpath)
      drafts.join("atalho_demo").make_symlink(outside)
      drafts.join("Outra").mkdir
      drafts.join("arquivo_demo").write("x")
      assert_equal %w[ pedidos_demo ], Extension::Draft.all.map(&:name)
      [ "../#{@packages.basename}/fora_demo", "atalho_demo", "arquivo_demo", ".", "", nil, "pedidos_demo/locales", "pedidos_demo\0", "pedidos\u2028demo", "\xFF", [ "pedidos_demo" ] ].each { assert_nil Extension::Draft.find(it), it.inspect }

      FileUtils.mv(drafts, "#{drafts}-longe")
      drafts.make_symlink("#{drafts}-longe")
      assert_empty Extension::Draft.all
      assert_nil Extension::Draft.find("pedidos_demo")
    ensure
      File.unlink(drafts) if drafts.symlink?
      FileUtils.rm_rf("#{drafts}-longe")
    end
  end

  test "keeps the folder his alone, whatever made it" do
    with_drafts do
      draft
      drafts.chmod(0o755)
      Extension::Draft.all
      assert_equal 0o700, drafts.stat.mode & 0o777
    end
  end

  test "lists the last ones that changed, up to a number, and counts the rest" do
    with_drafts do
      (0..Extension::Draft::KEPT).each { |n| drafts.join("massa#{n}").tap(&:mkpath).join("extension.yml").then { it.write("x"); File.utime(Time.at(n), Time.at(n), it) } }
      assert_equal (1..Extension::Draft::KEPT).map { "massa#{it}" }.reverse, Extension::Draft.all.map(&:name)
      assert_equal 1, Extension::Draft.listing.left_out
    end
  end

  test "reads the files that are there now, loads nothing and says when" do
    with_drafts do
      freeze_time do
        reading = draft.reading
        assert reading.ok?, reading.refusal
        assert_equal [ "Demo pedidos_demo", Current.time ], [ reading.package.manifest.title, reading.at ]
      end
      assert_nil Brain::Extensions.registry.package("pedidos_demo")
      assert_equal "new", Extension::Draft.find("pedidos_demo").standing

      edit_draft { it.sub("version: ", "versao: ") }
      assert_match(/versao/, Extension::Draft.find("pedidos_demo").reading.refusal)
    end
  end

  test "says that the files were changing, and not what half of them read as" do
    with_drafts do
      wrote = draft
      just_before(Brain::Extensions::Declarative::Publishable, :judge) { edit_draft(file: "records.yml") { "#{it}\n" } }
      assert_equal I18n.t("extensions.refusals.draft_changing"), wrote.reading.refusal
      assert Extension::Draft.find("pedidos_demo").reading.ok?
    end
  end

  test "refuses what this Brain has already by that name, a link in it, a program, and Brain's own file by another name" do
    with_drafts do
      write_records and read_packages
      assert_match(/O nome “pedidos_demo” já é do Brain ou de outra extensão/, draft.reading.refusal)
    end
    FileUtils.rm_rf(@packages.children)
    with_drafts do
      wrote = draft
      wrote.path.join("templates").mkpath
      wrote.path.join("templates/a.liquid").make_symlink("/etc/hosts")
      assert_match(/templates/, wrote.reading.refusal)
      FileUtils.rm_r(wrote.path.join("templates"))
      wrote.path.join("records.yml").chmod(0o755)
      assert_match(/records\.yml/, Extension::Draft.find("pedidos_demo").reading.refusal)
      wrote.path.join("records.yml").chmod(0o644)

      File.link(wrote.path.join("commands.yml"), @base.join("master.key"))
      Rails.application.config.credentials.key_path.then do |key|
        Rails.application.config.credentials.key_path = @base.join("master.key")
        assert_match(/commands\.yml/, Extension::Draft.find("pedidos_demo").reading.refusal)
      ensure
        Rails.application.config.credentials.key_path = key
      end
    end
  end

  test "is stamped by the disk alone: another stamp for a change of a file, a name or a mode, at any depth, and the same for none" do
    with_drafts do
      wrote = draft
      deep = wrote.path.join("a/b/c/d/e").tap(&:mkpath).join("fundo.txt").tap { it.write("x") }
      first = stamp_now
      wrote.reading
      assert_equal first, stamp_now
      changes = [ -> { edit_draft { "#{it} " } }, -> { edit_draft(file: "locales/pt-BR.yml") { "#{it} " } }, -> { deep.write("xy") }, -> { wrote.path.join("leia.txt").write("") }, -> { wrote.path.join("leia.txt").chmod(0o600) } ]
      stamps = [ first, *changes.map { it.call; stamp_now } ]
      assert_equal stamps.uniq, stamps
      wrote.path.join("leia.txt").delete
      assert_equal stamps[3], stamp_now
    end
  end

  test "looks at so many files of a draft and no more, the nearest first, and says there are others" do
    with_drafts do
      wrote = draft
      assert_not_predicate wrote, :more?
      crowd = wrote.path.join("arquivos/a").tap(&:mkpath)
      400.times { crowd.join("#{it}.js").write("") }
      before, looks = stamp_now, looked_at { assert_predicate Extension::Draft.find("pedidos_demo"), :more? }
      assert_equal 200, looks
      edit_draft(file: "locales/pt-BR.yml") { "#{it} " }
      assert_not_equal before, stamp_now, "a crowd in one folder hides nothing nearer"
    end
  end

  test "spends on all of the drafts what it spends on the most it keeps, however many there are" do
    with_drafts do
      many = 30
      many.times { |n| 100.times { |file| drafts.join("massa#{n}").tap(&:mkpath).join(file.to_s).write("") } }
      looks = looked_at { assert_equal many - Extension::Draft::KEPT, Extension::Draft.listing.left_out }
      assert_operator looks, :<=, 2_000
    end
  end

  test "says there are others when a folder of the draft will not open" do
    skip "root reads a closed folder" if Process.uid.zero?

    with_drafts do
      closed = draft.path.join("fechada").tap(&:mkdir)
      closed.chmod(0o000)
      assert_predicate Extension::Draft.find("pedidos_demo"), :more?
      before = stamp_now
      edit_draft(file: "locales/pt-BR.yml") { "#{it} " }
      assert_not_equal before, stamp_now, "one closed folder hides none of the others"
    ensure
      closed.chmod(0o700)
    end
  end

  test "has none in a folder he cannot read, and says so" do
    skip "root reads a closed folder" if Process.uid.zero?

    with_drafts do
      draft
      assert_not Extension::Draft.listing.closed
      [ 0o000, 0o300, 0o600 ].each do |mode|
        drafts.chmod(mode)
        assert_equal [ [], 0, true ], Extension::Draft.listing.deconstruct, mode.to_s(8)
        assert_nil Extension::Draft.find("pedidos_demo")
        assert_equal mode, drafts.stat.mode & 0o777
      end
    ensure
      drafts.chmod(0o700)
    end
  end

  test "is installed by the offer of any folder, from its own place, and says when its files are others again" do
    with_drafts do
      draft
      install_draft
      assert_equal "installed", Extension::Draft.find("pedidos_demo").standing
      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      assert_equal "broken", Extension::Draft.find("pedidos_demo").standing
      install_draft
      assert_equal "installed", Extension::Draft.find("pedidos_demo").standing
      assert_equal "folder", Extension.find_by!(name: "pedidos_demo").source

      edit_draft { it.sub("1.0.0", "1.1.0") }
      again = Extension::Draft.find("pedidos_demo")
      assert again.reading.ok?, again.reading.refusal
      assert_equal [ "changed", "1.0.0" ], [ again.standing, again.installed_version ]
      install_draft
      assert_equal "1.1.0", Extension.find_by!(name: "pedidos_demo").version
    end
  end

  test "says that an installed draft is different only when it read it and it is" do
    with_drafts do
      draft
      install_draft
      draft_now.path.join("records.yml").chmod(0o755)
      assert_equal [ false, "refused" ], draft_now.then { [ it.reading.ok?, it.standing ] }, "the same files, and one is a program"
      edit_draft { "nada" }
      assert_equal [ nil, "refused" ], draft_now.then { [ it.reading.package, it.standing ] }
      draft
      edit_draft { it.sub("1.0.0", "1.1.0") }
      draft_now.path.join("records.yml").chmod(0o755)
      assert_equal [ false, "changed" ], draft_now.then { [ it.reading.ok?, it.standing ] }
    end
  end

  test "opens no other folder of Brain's data to an offer" do
    with_drafts do
      draft
      [ drafts, drafts.join("pedidos_demo/locales"), @packages, drafts.join("../#{@packages.basename}/x") ].each do |path|
        path.mkpath
        assert_equal :offer_forbidden, assert_raises(Brain::Extensions::Refused, path.to_s) { in_person { Extension::Offer.take(path.to_s) } }.reason, path.to_s
      end
      drafts.join("atalho_demo").make_symlink(@packages)
      assert_equal :offer_link, assert_raises(Brain::Extensions::Refused) { in_person { Extension::Offer.take(drafts.join("atalho_demo").to_s) } }.reason
    end
  end

  test "opens the preview of the texts that were judged, one at a time, and a double press opens one" do
    with_drafts do
      2.times { preview_now }
      assert_equal %w[ preview ], @spawned, "the kind that ends with this Brain"
      previewed = Demo.current.previewed
      assert_equal draft_now.reading.package.digest, Demo.current.previewed_digest
      assert_equal 0o600, previewed.join("extension.yml").stat.mode & 0o777
      assert previewed.to_s.start_with?(@base.to_s)

      edit_draft { it.sub("1.0.0", "1.1.0") }
      assert_match(/só uma abre por vez/, assert_raises(Brain::Error::Validation) { preview_now }.message)
      assert_equal 1, @spawned.size

      let_go
      demo_folders.each { FileUtils.rm_rf(it.path) }
      demo_ready
      assert_match(/só uma abre por vez/, assert_raises(Brain::Error::Validation) { preview_now }.message, "the bakery's own demo is not it either")
      assert_equal [ %w[ preview supervise ], [ true, false ] ], [ @spawned, @held ], "the draft's alone waits on a pipe, which one with none would read as the end of this Brain"
    end
  end

  test "previews the files he was shown, and never what the agent wrote after they were read" do
    with_drafts do
      shown = draft_now.reading.package.digest
      read = draft_now.tap(&:reading)
      edit_draft { it.sub("1.0.0", "1.1.0") }
      assert_equal :draft_preview_moved, assert_raises(Brain::Extensions::Refused) { in_person { draft_now.preview(shown:) } }.reason
      assert_equal :draft_preview_moved, assert_raises(Brain::Extensions::Refused) { in_person { draft_now.preview(shown: nil) } }.reason
      assert_empty @spawned

      in_person { read.preview(shown:) }
      assert_match(/^version: "?1\.0\.0/, Demo.current.previewed.join("extension.yml").read)
    end
  end

  test "says where the preview stands, at its draft, at another and at one that is gone" do
    with_drafts do
      other = draft("encomendas_demo") { write_package("encomendas_demo") }
      at = ->(draft) { Extension::Draft::Preview.new(draft).then { [ it.standing, it.openable?, it.closable? ] } }
      assert_equal [ "none", true, false ], at.(draft)
      preview_now
      assert_equal [ [ "preparing", false, true ], [ "another", false, true ] ], [ at.(draft_now), at.(other) ]
      assert_equal [ "none", false, false ], at.(nil), "at no draft, while its own is there"

      FileUtils.rm_rf(drafts.join("pedidos_demo"))
      gone = Extension::Draft::Preview.new(nil)
      assert_equal [ "preparing", true, true, "pedidos_demo" ], [ gone.standing, gone.gone?, gone.closable?, gone.name ]

      draft
      let_go
      assert_equal [ [ "failed", true, true ], [ "none", true, false ] ], [ at.(draft_now), at.(other) ], "what one left when it died stands in nobody's way"
      demo_ready
      assert_equal [ "another", false, true ], at.(draft_now), "the bakery's own"
      assert_not_equal Extension::Draft::Preview.new(draft_now).mark, demo_ready(ends_at: 2.hours.from_now).then { Extension::Draft::Preview.new(draft_now).mark }, "another one as ready as the last"
      in_person { Demo.current.close }
      assert_equal [ "closing", false, false ], at.(draft_now)
    end
  end

  test "opens no preview of one that is not sound, nor of one that needs what a demo has not" do
    with_drafts do
      draft { write_records(manifest: { "requires" => { "forno_demo" => ">=1" } }) }
      write_package("forno_demo")
      read_packages
      assert_equal %w[ forno_demo ], draft_now.missing, draft_now.reading.refusal
      assert_equal :draft_preview_missing, assert_raises(Brain::Extensions::Refused) { preview_now }.reason

      edit_draft { "nada" }
      assert_equal :draft_not_sound, assert_raises(Brain::Extensions::Refused) { in_person { draft_now.preview(shown: "") } }.reason
      assert_empty @spawned
    end
  end

  test "takes away the files he was shown, and no others, following no link" do
    with_drafts do
      wrote = draft
      preview_now
      outside = @packages.join("diario").tap { it.write("do dono") }
      wrote.path.join("atalho").make_symlink(outside)
      shown = wrote.stamp
      just_before(File, :rename) { edit_draft { "#{it} " } }
      assert_equal :draft_moved, assert_raises(Brain::Extensions::Refused) { in_person { wrote.remove(shown:) } }.reason
      assert_predicate wrote.path, :directory?

      in_person { wrote.remove(shown: stamp_now) }
      assert_empty drafts.children
      assert_equal "closing", Demo.current.state
      assert_equal "do dono", outside.read
    end
  end

  test "closes no demo but the draft's own when one is taken away" do
    with_drafts do
      draft("encomendas_demo") { write_package("encomendas_demo") }
      preview_now
      in_person { Extension::Draft.find("encomendas_demo").then { it.remove(shown: it.stamp) } }
      assert_equal %w[ preparing pedidos_demo ], [ Demo.current.state, Demo.current.previewed_name ], "another draft's preview"

      let_go
      demo_folders.each { FileUtils.rm_rf(it.path) }
      demo_ready
      in_person { draft_now.remove(shown: stamp_now) }
      assert_empty drafts.children
      assert_equal "ready", Demo.current.state, "the bakery's"
    end
  end

  test "deletes one draft and nothing else that was on its way out" do
    with_drafts do
      draft
      left = drafts.join(".leaving-broas_demo-#{"0" * 16}").tap(&:mkdir)
      left.join("extension.yml").write("da crise")
      in_person { draft_now.remove(shown: stamp_now) }
      assert_equal "da crise", left.join("extension.yml").read
    end
  end

  test "keeps a draft that would not go whole, by its name, and another still goes" do
    skip "root deletes from a closed folder" if Process.uid.zero?

    with_drafts do
      draft("encomendas_demo") { write_package("encomendas_demo") }
      held = draft.path.join("fechada").tap(&:mkdir)
      held.join("leia.txt").write("x")
      held.chmod(0o500)
      assert_equal :draft_stuck, assert_raises(Brain::Extensions::Refused) { in_person { draft_now.remove(shown: stamp_now) } }.reason
      assert_predicate held.join("leia.txt"), :file?
      assert_equal %w[ encomendas_demo pedidos_demo ], Extension::Draft.all.map(&:name).sort
      in_person { Extension::Draft.find("encomendas_demo").then { it.remove(shown: it.stamp) } }
      assert_equal %w[ pedidos_demo ], drafts.children.map { it.basename.to_s }
    ensure
      held.chmod(0o700)
    end
  end

  test "keeps what it did not delete under a name that is free when the agent wrote another meanwhile, and says which" do
    with_drafts do
      wrote = draft
      edit_draft { "do primeiro" }
      just_before(Extension::Draft::Stamp, :look) do
        drafts.glob(".leaving-*").sole.join("leia.txt").write("mudou")
        wrote.path.mkdir
        wrote.path.join("extension.yml").write("do segundo")
      end
      refused = assert_raises(Brain::Extensions::Refused) { in_person { wrote.remove(shown: "0" * 64) } }
      assert_equal :draft_set_aside, refused.reason
      assert_match(/pedidos_demo_2/, refused.message)
      assert_equal [ "do segundo", "do primeiro" ], %w[ pedidos_demo pedidos_demo_2 ].map { drafts.join(it, "extension.yml").read }
      assert_empty drafts.glob(".leaving-*")
    end
  end

  test "brings back what a crash left on its way out, by a name that is free, deletes none of it and never fails" do
    with_drafts do
      draft
      long = "p" * 40
      [ "pedidos_demo", "broas_demo", long ].each_with_index { |name, n| drafts.join(".leaving-#{name}-#{n.to_s * 16}").tap(&:mkdir).join("extension.yml").write("era #{name}") }
      drafts.join(long).mkdir
      drafts.join(long, "extension.yml").write("outro")
      drafts.join(".leaving-link_demo-#{"9" * 16}").make_symlink(@packages)

      Extension::Draft.bring_back_left
      assert_equal [ "era pedidos_demo", "era broas_demo", "era #{long}" ], [ "pedidos_demo_2", "broas_demo", "#{"p" * 38}_2" ].map { drafts.join(it, "extension.yml").read }
      assert_equal [ ".leaving-link_demo-#{"9" * 16}" ], drafts.glob(".leaving-*").map { it.basename.to_s }, "a link is no draft"
      assert_not_equal "era pedidos_demo", drafts.join("pedidos_demo/extension.yml").read

      drafts.join(".leaving-broas_demo-#{"0" * 16}").mkdir
      drafts.chmod(0o500)
      assert_nothing_raised { Extension::Draft.bring_back_left }
      drafts.chmod(0o700)
      just_before(File, :open) { FileUtils.rm_rf(drafts) }
      assert_nothing_raised { Extension::Draft.bring_back_left }
      assert_not_predicate drafts, :exist?
    ensure
      drafts.chmod(0o700) if drafts.exist?
    end
  end

  test "leaves alone what is on its way out now" do
    with_drafts do
      wrote, seen = draft, nil
      shown = stamp_now
      just_before(Extension::Draft::Stamp, :look) { Extension::Draft.bring_back_left; seen = drafts.children.map { it.basename.to_s } }
      in_person { wrote.remove(shown:) }
      assert_match(/\A\.leaving-pedidos_demo-/, seen.sole)
      assert_empty drafts.children
    end
  end

  test "is previewed, installed and taken away by him alone, in person" do
    with_drafts do
      wrote = draft
      { agent: {}, unattended: {}, owner: { via: "cli" } }.each do |who, more|
        acting_as(who) do
          Current.set(presence: Current.presence, **more) do
            [ -> { wrote.preview(shown: wrote.reading.package.digest) }, -> { wrote.remove(shown: wrote.stamp) }, -> { Extension::Offer.take(wrote.path.to_s) } ].each { |act| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { act.call } }
          end
        end
      end
      acting_as(:agent) { Current.set(quote: "pode apagar") { assert_raises(Brain::Error::ForbiddenPresence) { wrote.remove(shown: wrote.stamp) } } }
      assert_predicate wrote.path, :directory?
      assert_empty @spawned
    end
  end

  private
    def draft_now = Extension::Draft.find("pedidos_demo") || draft
    def stamp_now = draft_now.stamp
    def preview_now = in_person { draft_now.then { |now| now.preview(shown: now.reading.package.digest) } }

    # How many entries were looked at meanwhile.
    def looked_at
      looks, count = 0, ->(*) { looks += 1; just_before(Extension::Draft::Stamp, :lstat, &count) }
      just_before(Extension::Draft::Stamp, :lstat, &count)
      yield
      looks
    ensure
      DiskFixtures::Seam::HOOKS.delete([ Extension::Draft::Stamp, :lstat, false ])
    end
end
