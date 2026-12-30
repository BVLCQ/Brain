require "test_helper"

# What the log keeps of what he writes, at production's level (spec/01 §8): the codes, the dates, the numbers and the
# closed choices, which is what a log is read for, and none of his words, whoever sent them and through which door.
class LogWordsTest < ActionDispatch::IntegrationTest
  include McpCalls

  HIS = "Ligar para a zuleica-demo".freeze
  PHONE = ("9" * 11).freeze

  # A param of tomorrow, in a command no list knows.
  class TomorrowsController < ApplicationController
    command "tomorrows.create", on: :create, kind: :fact, owner_word: "a test's command, which holds nothing of his", irreversible: true, ui: false,
      params: { recado: { type: :string, required: true }, dia: :date, quantos: :integer, urgente: :boolean, tamanho: { type: :string, enum: %w[ pequeno grande ] },
        tarefa: { type: :string, code: true }, itens: { type: :objects, fields: { dito: :string, peso: :integer } } }, example: { recado: "Oi" }

    def create = head(:no_content)
  end

  test "keeps a command's codes, dates and choices in the log, and filters what is written in their place" do
    get dev_session_path

    log = info_log { post "/tarefas.json", params: { title: HIS, due: "2026-12-30", priority: "alta", project: "PROJ-91", link: "https://example.com/zuleica" }, as: :json }
    assert_match(/"due" => "2026-12-30"/, log)
    assert_match(/"priority" => "alta"/, log)
    assert_match(/"project" => "PROJ-91"/, log)
    assert_no_match(/zuleica/i, log)

    log = info_log { post "/tarefas.json", params: { title: "Ligar", due: HIS, priority: HIS, project: HIS }, as: :json }
    assert_no_match(/zuleica/i, log)
  end

  test "keeps what is written of a person out of the log, over JSON, the form and MCP" do
    get dev_session_path
    person = { name: "Zuleica-demo", role: "fornecedora da zuleica", relation: "prima da zuleica", email: "zuleica-demo@example.com", aliases: [ "Zu zuleica" ] }

    assert_no_match(/zuleica/i, info_log { post "/pessoas.json", params: person, as: :json })
    # The page's face answers with the person's address, whose code is made of the name: an address is a record's code.
    log = info_log { post "/pessoas", params: { person: person.merge(name: "Outra zuleica-demo") } }
    assert_no_match(/zuleica/i, log.lines.grep_v(/Redirected to/).join)

    log = info_log { mcp_call("brain_people", { action: "add", params: person.merge(prov: "observado", source: "conversa com a zuleica") }, token: mcp_token(:write)) }
    assert_no_match(/zuleica/i, log)
    assert_match(/Processing by PeopleController#create/, log, "which command was called stays")
  end

  test "keeps what is written out of the log when the page's face raises the refusal" do
    get dev_session_path

    [ -> { get "/pessoas/#{CGI.escape("zuleica-demo")}?de=#{CGI.escape(HIS)}" }, -> { post "/pessoas", params: { person: { name: HIS, outro: HIS } } },
      -> { post "/documentos/notas", params: { note: { text: "" }, outro: HIS } }, -> { delete "/pessoas/zuleica-demo", params: { reason: HIS } } ].each do |call|
      log = info_log(&call)
      assert_no_match(/Ligar para|zuleica(?!-demo[?" ])/i, log)
    end
  end

  test "keeps a page's typed query out of the log, and the code in it" do
    get dev_session_path

    log = info_log { get "/tarefas?vista=lista&anotado=#{CGI.escape(HIS)}&depois=TASK-0901&dia=2026-12-30&telefone=#{PHONE}" }
    assert_match(/Started GET "\/tarefas\?vista=\[FILTERED\]&anotado=\[FILTERED\]&depois=TASK-0901&dia=2026-12-30&telefone=\[FILTERED\]"/, log)
  end

  test "keeps the text of a command of tomorrow out of the log with nothing said about it" do
    with_routing do |set|
      set.draw do
        get "/dev/session" => "dev/sessions#show", as: :dev_session
        post "/amanha" => "log_words_test/tomorrows#create"
        root to: "home#show"
      end
      get "/dev/session"

      log = info_log do
        post "/amanha.json", as: :json, params: { recado: HIS, dia: "2026-12-30", quantos: 3, urgente: true, tamanho: "grande", tarefa: "TASK-0901", itens: [ { dito: HIS, peso: 7 } ] }
      end
      assert_no_match(/zuleica/i, log)
      [ '"dia" => "2026-12-30"', '"quantos" => 3', '"urgente" => true', '"tamanho" => "grande"', '"tarefa" => "TASK-0901"', '"peso" => 7', '"recado" => "[FILTERED]"' ].each { assert_includes log, it }

      log = info_log { post "/amanha.json", params: { recado: PHONE, dia: HIS, tamanho: HIS, tarefa: HIS }, as: :json }
      assert_no_match(/zuleica|#{PHONE}/i, log)
    end
  end

  test "keeps a file's name out of the log, when it is written, read and deleted" do
    get dev_session_path

    log = info_log do
      post "/documentos/notas.json", params: { text: "Zuleica pediu desconto no forno" }, as: :json
      assert_response :success
      file = Original.last.file
      assert_match(/zuleica/i, file.key)
      file.service.upload("2026/12/notes/zuleica.md", StringIO.new("oi"), checksum: file.checksum) rescue ActiveStorage::IntegrityError
      file.download
      file.service.delete_prefixed(file.key)
      file.service.delete(file.key)
    end

    assert_match(%r{Uploaded file to key: \d{4}/\d{2}/notes/\[FILTERED\] \(checksum}, log)
    assert_match(/Downloaded file from key: .*\[FILTERED\]/, log)
    assert_match(/Deleted files by key prefix: .*\[FILTERED\]/, log)
    assert_match(/Deleted file from key: .*\[FILTERED\]/, log)
    assert_no_match(/zuleica/i, log)
  end

  test "keeps the name of a file he sends out of the log" do
    get dev_session_path
    sent = Rack::Test::UploadedFile.new(StringIO.new("oi"), "text/plain", original_filename: "zuleica.txt")

    log = info_log { post "/tarefas", params: { task: { title: "Ligar", files: [ sent ] }, sent: } }
    assert_match(/UploadedFile/, log)
    assert_no_match(/zuleica/i, log)
    assert_equal "zuleica.txt", request.params["sent"].original_filename, "the request itself keeps it"
  end

  test "keeps the name of a file Brain hands over out of the log" do
    log = info_log do
      ActiveSupport::Notifications.instrument("send_data.action_controller", filename: "Conversa com a zuleica.pdf")
      ActiveSupport::Notifications.instrument("send_file.action_controller", path: "/pasta/zuleica.pdf")
    end

    assert_match(/Sent data/, log)
    assert_match(/Sent file/, log)
    assert_no_match(/zuleica/i, log)
  end

  test "keeps a job's texts out of the log, and which record it is for in it" do
    job = Class.new(ApplicationJob) { def self.name = "RecadoJob"; def perform(*) = nil }

    log = info_log { job.perform_now(people(:marina_demo), HIS, 7, "2026-12-30", { "recado" => [ HIS ], quando: :hoje }) }
    assert_match(%r{Performing RecadoJob .* with arguments: #<GlobalID:.*gid://.*/Person/#{people(:marina_demo).id}>>, "\[FILTERED\]", 7, "2026-12-30"}, log)
    assert_no_match(/zuleica/i, log)
  end

  private
    # What the log keeps at production's level.
    def info_log(&)
      written = StringIO.new
      logger = ActiveSupport::Logger.new(written, level: :info)
      Rails.logger.broadcast_to(logger)
      yield
      written.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end
end
