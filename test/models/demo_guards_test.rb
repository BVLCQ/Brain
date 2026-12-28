require "test_helper"
require_relative "../support/demo_fixtures"
require_relative "../support/drop_fixtures"

# What a Brain that is the demo refuses to do (Demo.refuse_inside): whatever reaches past its own folder, to the owner's files,
# programs, accounts and servers. Each refusal is shown beside the same act outside the demo, or by a kind that has none.
class DemoGuardsTest < ActiveSupport::TestCase
  include DemoFixtures
  include DropFixtures

  setup { Rails.configuration.x.demo = true }
  teardown { Rails.configuration.x.demo = false }

  test "calls no host for any purpose, on this machine either, and lists what it refused" do
    (Outbound::PURPOSES + [ "extension.fornecedores" ]).each do |purpose|
      %w[ http://127.0.0.1:1234/v1 http://localhost:8888/ https://api.github.com/ ].each do |url|
        refused = assert_raises(Outbound::Refused, "#{purpose} #{url}") { Outbound.request(purpose, url, payload_class: "none") }
        assert_equal :demo, refused.reason
      end
    end
    assert_empty EgressEntry.where(allowed: true)
  end

  test "starts no live job of any kind" do
    assert_no_difference -> { Run.count } do
      acting_as(:owner) { Run.kinds.each_key { |kind| assert_refused(kind) { Run.start(kind) } } }
    end
  end

  test "is no installed Brain, and keeps its agents' home in its own data" do
    machine = Health::Machine.new
    Rails.env = "production"
    before, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], @owner.to_s

    assert_not machine.installed?
    assert Harness::Machine.new.home.root.start_with?(@health_machine.data_dir.realpath.to_s)
    Rails.configuration.x.demo = false
    assert machine.installed?
  ensure
    ENV["BRAIN_DATA_DIR"] = before
    Rails.env = "test"
  end

  test "takes no file of the owner's, by a copy or by a move" do
    file = drop_file(drop_folder.join("contrato.md"))

    [ true, false ].each { |move| assert_refused(move) { drop(file, move:) } }
    assert_equal "conteúdo de contrato.md", file.read
  end

  test "turns on the one package it is a preview of, and still no other" do
    folder = left_folder
    folder.data.mkpath
    folder.package.join("processes").mkpath
    @health_machine.data_dir = folder.data

    acting_as(:owner) do
      extensions(:processes).turn_on
      assert_refused("focus") { extensions(:focus).turn_on }
    end
    assert_equal [ true, false ], [ extensions(:processes), extensions(:focus) ].map { it.reload.enabled? }
  end

  test "turns on no extension but the bakery's own, and no developer mode" do
    acting_as(:owner) do
      Extension.where.not(name: DemoContent::EXTENSIONS).each { |extension| assert_refused(extension.name) { extension.turn_on } }
      assert_refused(:developer_mode) { Preference.current.turn_on_developer_mode(typed: "ok") }
    end
    assert_not Preference.current.developer_mode
  end

  test "keeps copies in no folder but its own" do
    @owner.join("copias").mkdir

    assert_refused(:folder) { Backup::Folder.choose(@owner.join("copias").to_s) }
    assert_empty @owner.join("copias").children
  end

  test "is filled in production only in a folder that proves to be a demo's, and only when it is one" do
    folder = left_folder
    database = folder.path.join("data/storage/production.sqlite3")
    @health_machine.remove
    @health_machine.data_dir = folder.data
    assert throwaway?(database)

    assert_not throwaway?(@owner.join("production.sqlite3").tap { it.write("do dono") }), "another database"
    folder.path.join("mark").write("outra")
    assert_not throwaway?(database), "a folder that is no demo's"
    folder.path.join("mark").write(Brain::Demo::Folder.mark_of(folder.path, folder.path.lstat))
    Rails.configuration.x.demo = false
    assert_not throwaway?(database), "a Brain that is no demo"
  end

  test "follows no restart of the owner's release" do
    script = <<~RUBY
      puma = Class.new { def method_missing(name, *arguments) = puts([ name, *arguments ].join(" ")) }.new
      puma.instance_eval(File.read(#{Rails.root.join("config/puma.rb").to_s.inspect}))
    RUBY
    plugins = [ {}, { "BRAIN_DEMO" => "1" } ].map { |env| Open3.capture2(env, RbConfig.ruby, "-e", script).first[/plugin tmp_restart/] }

    assert_equal [ "plugin tmp_restart", nil ], plugins
  end

  private
    def throwaway?(database) = DemoContent.send(:throwaway?, database.to_s)

    def assert_refused(what, &)
      error = assert_raises(Brain::Error::Validation, what.to_s, &)
      assert_equal I18n.t("demo.refusals.inside"), error.message, what
    end
end
