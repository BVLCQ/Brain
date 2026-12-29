require "test_helper"
require "support/draft_fixtures"

# A draft of his agent's (P7-06d, ADR-0030 items 63 to 65): where it is, what its files say now, and what only he does with it.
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
      assert_equal 1, Extension::Draft.left_out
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

  test "is stamped by the disk alone: another stamp for a change of a file, a name or a mode, and the same for none" do
    with_drafts do
      wrote = draft
      first = wrote.stamp
      wrote.reading
      assert_equal first, wrote.stamp
      stamps = [ first, *[ -> { edit_draft { "#{it} " } }, -> { wrote.path.join("leia.txt").write("") }, -> { wrote.path.join("leia.txt").chmod(0o600) } ].map { it.call; wrote.stamp } ]
      assert_equal stamps.uniq, stamps
      wrote.path.join("leia.txt").delete
      assert_equal stamps.second, wrote.stamp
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

  test "takes away the files he was shown, and no others, following no link" do
    with_drafts do
      wrote = draft
      outside = @packages.join("diario").tap { it.write("do dono") }
      wrote.path.join("atalho").make_symlink(outside)
      shown = wrote.stamp
      just_before(File, :rename) { edit_draft { "#{it} " } }
      assert_equal :draft_moved, assert_raises(Brain::Extensions::Refused) { in_person { wrote.remove(shown:) } }.reason
      assert_predicate wrote.path, :directory?

      drafts.join(".leaving-morto").mkdir
      in_person { wrote.remove(shown: wrote.stamp) }
      assert_empty drafts.children
      assert_equal "do dono", outside.read
    end
  end

  test "is installed and taken away by him alone, in person" do
    with_drafts do
      wrote = draft
      { agent: {}, unattended: {}, owner: { via: "cli" } }.each do |who, more|
        acting_as(who) do
          Current.set(presence: Current.presence, **more) do
            [ -> { wrote.remove(shown: wrote.stamp) }, -> { Extension::Offer.take(wrote.path.to_s) } ].each { |act| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { act.call } }
          end
        end
      end
      acting_as(:agent) { Current.set(quote: "pode apagar") { assert_raises(Brain::Error::ForbiddenPresence) { wrote.remove(shown: wrote.stamp) } } }
      assert_predicate wrote.path, :directory?
    end
  end

  private
    def draft_now = Extension::Draft.find("pedidos_demo") || draft
end
