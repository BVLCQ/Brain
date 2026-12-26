require "test_helper"

# Conectores e fontes, answered (P8-04d): the kinds it offers, all that he ticked listed or none of it, each refusal in the
# words of Fontes and Repositórios, and when the step is settled.
class Setup::SourceChoicesTest < ActiveSupport::TestCase
  include ConnectedAgent, DiskFixtures, GitFixtures

  setup do
    Extension.update_all(enabled: false)
    Harness.delete_all
    AccessToken.delete_all
  end

  test "offers the kinds of the extensions that are on, but the document a record links to, with nothing ticked" do
    assert_empty choices.cards
    turn_on "google", "git_repos"

    assert_equal %w[ drive gcal github gmail ], choices.cards.map(&:key).sort
    assert_empty choices.cards.select(&:ticked)
    assert_equal %w[ granola jira slack ], choices.off.keys.sort
    assert_not_includes choices.off.values.flatten.map(&:key), Source::WATCHED_KIND
  end

  test "lists what he ticked, and a repository by its folder" do
    turn_on "google", "git_repos"
    folder = File.join(File.realpath(Dir.mktmpdir("pasta-demo")), "forno-site-demo").tap { remote_with_clone(it) }

    saved = save({ "gmail" => ticked("caixa-principal"), "github" => ticked(folder), "gcal" => { "name" => "" } })
    assert_equal [ %w[ gmail caixa-principal ] ], Source.pluck(:kind, :key)
    assert_equal [ folder ], Repository.pluck(:path)
    assert_equal 2, saved.added.size
    assert_equal [ [ "caixa-principal" ], [ "forno-site-demo" ] ], [ listed("gmail").map(&:key), listed("github").map(&:name) ]
    assert_equal 2, choices.count
  end

  test "lists nothing when one is refused, and says why beside it with what he typed" do
    turn_on "google", "git_repos"
    refused = save({ "gmail" => ticked("caixa-principal"), "gcal" => ticked("Agenda Principal!"), "github" => ticked("/pasta/que/nao/existe-demo") }, taken: false)

    assert_empty Source.all
    assert_empty Repository.all
    assert_empty refused.added
    errors = refused.cards.to_h { [ it.key, it.error ] }.compact
    assert_equal %w[ gcal github ], errors.keys.sort
    assert_match(/\AUse só minúsculas.*agenda-principal/, errors["gcal"])
    assert_no_match(/existe-demo/, errors["github"])
    assert_equal [ "Agenda Principal!", true ], refused.cards.find { it.key == "gcal" }.then { [ it.name, it.ticked ] }
  end

  test "refuses a name he typed and did not tick, never losing it in silence" do
    turn_on "google"
    refused = save({ "gmail" => { "name" => "caixa-principal" } }, taken: false)
    assert_match(/não marcou/, refused.cards.find { it.key == "gmail" }.error)
  end

  test "refuses a kind whose extension went off since, over the cards, and lists none" do
    turn_on "google"
    { "slack" => ticked("canal-expansao-demo"), "github" => ticked("/tmp"), "jira" => { "name" => "projeto-forno" } }.each do |kind, sent|
      refused = save({ "gmail" => ticked("caixa-principal"), kind => sent }, taken: false)
      assert_match(/está desligada/, refused.error, kind)
      assert_empty Source.all
    end
  end

  test "refuses one that another tab listed first" do
    turn_on "google"
    save({ "gmail" => ticked("caixa-principal") })
    assert_match(/\AJá existe/, save({ "gmail" => ticked("caixa-principal") }, taken: false).cards.find { it.key == "gmail" }.error)
    assert_equal 1, Source.count
  end

  test "asks only while an extension reads sources, and is settled once he has one, read or not" do
    standing = -> { Setup.new.then { |setup| setup.find("conectores").then { [ setup.asks?(it), setup.settled?(it) ] } } }
    assert_equal [ false, true ], standing.call
    turn_on "google"
    assert_equal [ true, false ], standing.call

    source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-principal") }
    assert_equal [ true, true ], standing.call
    off = acting_as(:owner) { Source.add(kind: "gcal", key: "agenda-principal") }
    [ source, off ].each { it.update_columns(enabled: false) }
    assert_equal [ true, true ], standing.call, "he turned them off himself"

    source.update_columns(enabled: true)
    Extension.update_all(enabled: false)
    turn_on "slack"
    assert_equal [ true, false ], standing.call, "what stopped with its extension is not of these"
    assert_equal [ source ], choices.stopped(choices.off["google"]), "not the one he stopped himself"
  end

  test "counts a repository only while Repositórios git is on" do
    turn_on "google"
    Repository.insert({ path: "/pasta/forno-site-demo", created_at: Time.current, updated_at: Time.current })
    assert_not Setup::SourceChoices.any_listed?
    turn_on "git_repos"
    assert Setup::SourceChoices.any_listed?
  end

  test "knows the tools by any agent of his that is connected, guesses none, and says what Fontes says" do
    turn_on "google", "slack", "git_repos"
    known = -> { choices.then { |now| now.cards.reject { it.kind.toolless? }.map(&:key).sort } }
    assert_equal %w[ drive gcal github gmail ], known.call, "no agent yet: some agent's are known"

    connect_agent "codex"
    assert_equal %w[ github ], known.call
    source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-principal") }
    assert_predicate source, :toolless?
    source.update_columns(read_tools: %w[ mcp__gmail_demo__search ])
    assert_not_predicate source, :toolless?, "he named them"
    source.update_columns(read_tools: [])

    connect_agent "hermes"
    assert_equal %w[ github ], known.call
    connect_agent
    assert_equal %w[ drive gcal github gmail ], known.call, "one of his agents reads it, whichever was connected first"
    assert_not_predicate source, :toolless?
  end

  test "is the owner's in person or in his words, never an agent's or an unattended run's" do
    turn_on "google"
    %i[ agent unattended ].each do |who|
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { Setup::SourceChoices.new("gmail" => ticked("caixa-principal")).save } }
      assert_empty Source.all
    end
  end

  private
    def choices = Setup::SourceChoices.new
    def ticked(name) = { "read" => "1", "name" => name }
    def listed(kind) = choices.cards.find { it.key == kind }.listed

    def save(given, taken: true)
      Setup::SourceChoices.new(given).tap { |choices| assert_equal taken, acting_as(:owner) { choices.save } }
    end
end
