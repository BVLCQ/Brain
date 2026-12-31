require "test_helper"

# The search index (spec/02 §5, P1-12), ported from Brain 2's test_index.py and test_index_fixes.py: accents fold on
# both sides, codes are found in any accepted form, the title weighs three times, and every term is required before
# any one term is. Fixtures skip callbacks, so the setup indexes them the way a save would.
class SearchTest < ActiveSupport::TestCase
  include TaskTestHelper

  SEARCHABLE = [ Person, Task, Decision, Win, Original, Artifact ].freeze

  setup do
    SEARCHABLE.each { it.find_each(&:reindex) }
  end

  test "builds the FTS5 table with the accent-folding tokenizer, and keeps it in db/schema.rb" do
    sql = ActiveRecord::Base.connection.select_value("SELECT sql FROM sqlite_master WHERE name = 'search_records_fts'")

    assert_match(/USING fts5\s*\(.*tokenize='unicode61 remove_diacritics 2'/m, sql)
    assert_includes Rails.root.join("db/schema.rb").read,
      %(create_virtual_table "search_records_fts", "fts5", ["code", "title", "content", "tokenize='unicode61 remove_diacritics 2'"])
  end

  test "writes itself again whole: the entry never written, the old one, and none for a record that is gone" do
    Rails.application.eager_load!
    assert_equal ApplicationRecord.descendants.select { it.try(:_index_reflections)&.key?(:searchable) }.map(&:name).sort, Search::MODELS.sort
    whole = entries
    missing, old = tasks(:forno), decisions(:vespera_natal)
    Search.index.remove(missing)
    ActiveRecord::Base.connection.execute("UPDATE search_records_fts SET title = 'antigo' WHERE rowid = #{Search::Record.find_by!(searchable_type: "Decision", searchable_id: old.id).id}")
    gone = Win.new(id: 987_654, title: "Ganho que não existe", code: "WIN-9999")
    Search.index.add(gone)
    assert_not_equal whole, entries

    2.times { Search::RebuildJob.perform_now }
    assert_equal whole, entries
  end

  test "finds a record whatever the accents and the case, on either side" do
    %w[ orcamento orçamento ORÇAMENTO Orcamento ].each do |text|
      assert_includes codes_for(text), "TASK-0903", text
    end

    assert_includes codes_for("vespera natal"), "DEC-0903"
    assert_includes codes_for("Véspera de Natal"), "DEC-0903"
    assert_includes found("sonia"), people(:sonia_demo)
    assert_includes found("SÔNIA"), people(:sonia_demo)
    assert_includes found("reuniao obra"), artifacts(:obra)
  end

  test "folds a letter with two diacritics, which remove_diacritics 1 would leave" do
    acting_as(:owner) { Win.record(title: "Pão de queijo no Hội chợ da praça") }

    assert_includes codes_for("hoi cho"), Win.last.code
  end

  test "finds a record by its code, in any accepted form" do
    [ "TASK-0901", "task-0901", "TASK-901", "A-0901", "a-901" ].each do |text|
      assert_equal tasks(:forno), found(text).first, text
    end

    assert_equal decisions(:vespera_natal), found("D-0903").first
    assert_equal wins(:vitrine_natal), found("E-0902").first
    assert_equal people(:marina_demo), found("marina-demo").first
  end

  test "finds an original and its artifact by the original's code, one document under two tabs" do
    assert_equal [ originals(:reuniao_obra), artifacts(:obra) ].to_set, found("SRC-0901").to_set
  end

  test "weighs the title three times the rest of the text" do
    acting_as(:owner) do
      Win.record(title: "Muro", result: "Alvenaria")
      Win.record(title: "Alvenaria nova do salão dos fundos", result: "Conferida com o mestre de obras na sexta à tarde")
    end

    assert_equal [ "Alvenaria nova do salão dos fundos", "Muro" ], found("alvenaria").map(&:title)
  end

  test "needs every term, then any one term, marked partial" do
    query = Search::Query.new("orcamento forno")
    assert_not query.partial?
    assert_equal [ tasks(:orcamento_forno), decisions(:forno_misto) ], query.records

    query = Search::Query.new("orcamento inexistentezz")
    assert query.partial?
    assert_includes query.records, tasks(:orcamento_forno)
  end

  test "keeps a record the partial search finds by two terms once, at its best" do
    query = Search::Query.new("forno lenha inexistentezz")

    assert query.partial?
    assert_equal query.records.uniq, query.records
    assert_equal query.records.sort_by { it.hit.score }, query.records
  end

  test "finds nothing for nothing, one-letter words and unknown words" do
    [ "", "   ", nil, "a e o", "zzzqqqxxx", "zzzqqq xxxyyy", "\u2028\u0085\u2029" ].each do |text|
      query = Search::Query.new(text)

      assert_empty query.records, text.inspect
      assert_not query.partial?
    end
  end

  test "reads search syntax as plain words" do
    [ %("forno), "forno AND", "NOT forno", "forno*", "(forno", "forno OR lenha", "forno^", "{code}: forno",
      "forno --", "** forno", "forno ++ lenha", "^^ forno", "forno ||", "inexistentezz -- forno" ].each do |text|
      assert_includes Search::Query.new(text).records, tasks(:forno), text
    end

    [ "--", "**", "++", "^^", "||", "xyzzy --" ].each do |text|
      assert_empty Search::Query.new(text).records, text
    end
  end

  test "reads past bytes that are no text" do
    assert_includes Search::Query.new("forno \x80").records, tasks(:forno)
  end

  test "reads a column filter as one phrase, as Brain 2 did" do
    assert_empty Search::Query.new("título:forno").records
    assert_includes Search::Query.new("forno-a-lenha").records, tasks(:forno)
  end

  test "folds the separators Python strips" do
    assert_includes Search::Query.new("forno\u2028lenha\u0085").records, tasks(:forno)
  end

  test "stops at the limit" do
    assert_equal 1, Search::Query.new("forno", limit: 1).records.size
    assert_empty Search::Query.new("forno", limit: 0).records
  end

  test "follows the domain methods that write the records" do
    task = acting_as(:owner) { Task.open(title: "Trocar a lâmpada da vitrine") }
    assert_includes found("lampada"), task

    acting_as(:owner) { task.close(how: "Trocada por uma de LED", outcome: "Vitrine acesa à noite") }
    assert_includes found("noite"), task

    acting_as(:owner) { task.edit(title: "Trocar o letreiro") }
    assert_not_includes found("lampada"), task
    assert_includes found("letreiro"), task
  end

  test "finds a person by an alias as soon as it is added, and no longer once it is gone" do
    nickname = people(:caio_demo).aliases.create!(name: "Mestre-de-obras-demo")
    assert_includes found("mestre obras"), people(:caio_demo)

    nickname.destroy!
    assert_not_includes found("mestre obras"), people(:caio_demo)
  end

  test "drops a removed artifact from the index" do
    artifact = artifacts(:receitas)
    acting_as(:owner) do
      artifact.original.return_to_inbox
      artifact.remove
    end

    assert_not_includes found("receitas"), artifact
  end

  test "scopes a model's own search to that model" do
    assert_equal [ Task ], Task.search("forno").results.map(&:class).uniq
  end

  private
    # What each record is found by.
    def entries
      ActiveRecord::Base.connection.select_rows("SELECT searchable_type, searchable_id, search_records_fts.code, search_records_fts.title, search_records_fts.content " \
        "FROM search_records JOIN search_records_fts ON search_records_fts.rowid = search_records.id ORDER BY 1, 2")
    end

    def found(text)
      Search::Query.new(text).records
    end

    def codes_for(text)
      found(text).map { it.try(:code) }
    end
end
