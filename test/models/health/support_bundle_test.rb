require "test_helper"

# The support bundle (spec/08 §9): one zip for troubleshooting, with no data and no secrets. The proof is a set of
# canaries: the owner's records, a file's name, a credential, the master key, the environment and a log full of all of
# them, none of which may reach any byte of the zip.
class Health::SupportBundleTest < ActiveSupport::TestCase
  include TaskTestHelper

  CANARY_ENV = "BRAIN_SUPPORT_CANARY"

  setup do
    @data = @health_machine.data_dir
    @secret = "sk-canario-#{SecureRandom.hex(8)}"
    @master_key = SecureRandom.hex(16)
    @env_value = "canario-do-ambiente-#{SecureRandom.hex(4)}"
    ENV[CANARY_ENV] = @env_value

    Credential.create!(key: "canario", value: @secret)
    @data.join("master.key").write(@master_key)
    File.delete(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))

    @health_machine.log_file.dirname.mkpath
    @health_machine.log_file.write(<<~LOG)
      [abc] Started POST "/tarefas" for 127.0.0.1
      [abc] Parameters: {"task"=>{"title"=>"#{tasks(:forno).title}", "note"=>"#{people(:marina_demo).name}"}}
      [abc] Completed 302 Found in 12ms
      [def] Started GET "/configuracoes/memoria" for 127.0.0.1
      [def] ActiveRecord::RecordNotFound (Couldn't find Task with title=#{tasks(:forno).title})
      [def] Completed 404 Not Found in 3ms
      [ghi] SQLite3::BusyException: database is locked
      [ghi] CanarioDaPadariaError: #{@secret} #{@master_key} #{@env_value}
      [ghi] Completed 500 Internal Server Error in 5ms
    LOG
    @health_machine.install_status_file.dirname.mkpath
    @health_machine.install_status_file.write(<<~STATUS)
      result=failed
      step=Preparar o banco de dados
      message=unable to open database file at #{Dir.home}/padaria
      version=3.0.0
      system=Linux
      arch=x86_64
      log=~/.local/state/brain/install-2026-12-14.log
      step.1=Conferir o sistema|ok|0
      HINDSIGHT_API_LLM_API_KEY=#{@secret}
    STATUS
  end

  teardown { ENV.delete(CANARY_ENV) }

  test "carries no data and no secret in any byte of the zip" do
    zip = Health::SupportBundle.new.to_zip

    canaries = [ tasks(:forno).title, people(:marina_demo).name, "manual-do-forno.md", @secret, @master_key, @env_value, Dir.home,
      "CanarioDaPadariaError", "Couldn't find", *Task.pluck(:title), *Person.pluck(:name) ]
    canaries.each { assert_not_includes zip, it.b, "the bundle carries #{it.inspect}" }
  end

  test "is a zip of a manifest and the installer's status lines" do
    entries = unzip(Health::SupportBundle.new.to_zip)

    assert_equal %w[ manifest.json last-install.txt ], entries.keys
    assert_equal [ "result=failed", "step=Preparar o banco de dados", "version=3.0.0" ], entries["last-install.txt"].lines(chomp: true).first(3)
    assert_not_includes entries["last-install.txt"], "message="
    assert_not_includes entries["last-install.txt"], "padaria"
    assert_not_includes entries["last-install.txt"], "HINDSIGHT"
  end

  test "names each check by its level, the key of its cause and its fix, never the cause" do
    manifest = JSON.parse(unzip(Health::SupportBundle.new.to_zip)["manifest.json"])

    assert_equal Brain::Constants::VERSION, manifest["brain"]
    originals = manifest["checks"].find { it["check"] == "originals" }
    assert_equal({ "check" => "originals", "level" => "erro", "reason" => "missing", "fix" => "originals" }, originals.except("checked_at"))
    assert manifest["checks"].none? { it.key?("cause") }
  end

  test "names only the official extensions that are on, and only their checks, never a declarative or local one's" do
    extensions(:hindsight).update_columns(enabled: true)
    extensions(:recall_lite).update_columns(enabled: true)
    findings = [ [ "hindsight.reachable", "Memória" ], [ "recall_lite.sabores", "Sabores da marina-demo" ] ].map do |check, label|
      Health::Checks::Finding.new(check:, level: "ok", cause: "sem dados", reason: "extension", label:)
    end

    manifest = JSON.parse(unzip(Health::SupportBundle.new(report: Struct.new(:findings).new(findings)).to_zip)["manifest.json"])

    assert_equal %w[ hindsight ], manifest["extensions"]
    assert_equal %w[ hindsight.reachable ], manifest["checks"].map { it["check"] }
    assert_not_includes manifest.to_json, "recall_lite"
  end

  test "reads the log down to the answers' statuses and the exceptions Brain knows" do
    log = JSON.parse(unzip(Health::SupportBundle.new.to_zip)["manifest.json"])["log"]

    assert_equal 9, log["lines"]
    assert_equal({ "302" => 1, "404" => 1, "500" => 1 }, log["statuses"])
    assert_equal({ "ActiveRecord::RecordNotFound" => 1, "SQLite3::BusyException" => 1 }, log["exceptions"])
  end

  test "is made without the installer's status or a log when there are none" do
    @health_machine.install_status_file.delete
    @health_machine.log_file.delete

    entries = unzip(Health::SupportBundle.new.to_zip)

    assert_equal %w[ manifest.json ], entries.keys
    assert_equal({ "lines" => 0, "statuses" => {}, "exceptions" => {} }, JSON.parse(entries["manifest.json"])["log"])
  end

  test "names the file by when it was made" do
    assert_equal "brain-suporte-20261214-150000.zip", Health::SupportBundle.new.filename
  end

  private
    # Reads the zip back by its central directory, as an unzip tool would, and checks each entry's CRC-32.
    def unzip(zip)
      count, offset = zip[-22..].unpack("Vv4V2").values_at(4, 6)
      count.times.each_with_object({}) do |_, entries|
        signature, crc, size, name_size, local = zip.byteslice(offset, 46).unpack("V x12 V V x4 v x12 V")
        assert_equal 0x02014b50, signature
        name = zip.byteslice(offset + 46, name_size)
        local_name_size = zip.byteslice(local + 26, 2).unpack1("v")
        content = zip.byteslice(local + 30 + local_name_size, size)
        assert_equal crc, Zlib.crc32(content), name
        entries[name.force_encoding(Encoding::UTF_8)] = content.force_encoding(Encoding::UTF_8)
        offset += 46 + name_size
      end
    end
end
