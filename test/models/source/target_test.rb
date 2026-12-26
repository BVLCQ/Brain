require "test_helper"

# What a source reads, in the owner's words (`target`, P4-13d, ADR-0019 item 30): apart from the short name, never invented, one
# line whoever writes it, his alone to change, and back with every undo.
class Source::TargetTest < ActiveSupport::TestCase
  # Each Unicode line break, the controls, a bidirectional mark and a zero-width one, as they may be pasted.
  HOSTILE = { "canal\nsócios" => "canal sócios", "canal\r\n\tsócios" => "canal sócios", "canal\u2028sócios" => "canal sócios", "canal\u2029sócios" => "canal sócios",
    "canal\u0085sócios" => "canal sócios", "canal\e[31m sócios\a" => "canal sócios", "canal \u202Esócios\u200B" => "canal sócios", "  “canal”  'sócios' \"x\" " => "“canal” 'sócios' \"x\"" }.freeze

  setup { turn_on "slack", "git_repos" }

  test "keeps his words apart from the short name, and nothing where he said nothing" do
    said, silent = add("socios", target: "o canal dos sócios"), add("obra")

    assert_equal [ "socios", "o canal dos sócios" ], [ said.key, said.target ]
    assert_nil silent.target
    [ "", "  ", "\u2028", "\u200B" ].each_with_index { |blank, index| assert_nil add("vazio-#{index}", target: blank).target, blank.inspect }
  end

  test "makes one line of whatever is written, with nothing hidden in it" do
    HOSTILE.each_with_index { |(written, kept), index| assert_equal kept, add("canal-#{index}", target: written).reload.target, written.inspect }
  end

  test "takes 500 characters, and refuses one more without writing it" do
    source = add("socios", target: "é" * 500)
    error = assert_raises(Brain::Error::Validation) { add("outra", target: "é" * 501) }
    assert_equal [ "target", "source_added: o que ler é longo demais — no máximo 500 caracteres" ], [ error.details[:field].to_s, error.message ]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Source.find(source.id).revise(target: "é" * 501) } }
    assert_equal [ 1, "é" * 500 ], [ Source.count, source.reload.target ]
  end

  test "records an edit of it alone, none when nothing changed, and undoes and redoes it" do
    source = add("socios", target: "o canal dos sócios")
    revise source, target: "o canal da obra"
    event = source.events.order(:id).last
    assert_equal [ { "target" => "o canal dos sócios" }, { "target" => "o canal da obra" } ], event.particulars.values_at("before", "after")
    assert_no_difference(-> { Event.count }) { revise source, target: " o canal\nda obra " }

    acting_as(:owner) { event.undo }
    assert_equal "o canal dos sócios", source.reload.target
    acting_as(:owner) { source.events.order(:id).last.undo }
    assert_equal "o canal da obra", source.reload.target

    revise source, target: ""
    assert_nil source.reload.target
    acting_as(:owner) { source.events.order(:id).last.undo }
    assert_equal "o canal da obra", source.reload.target
  end

  test "brings a source back with what it read, and one that was taken off before this was kept with nothing" do
    source = add("socios", target: "o canal dos sócios")
    acting_as(:owner) { source.remove }
    removal = Event.where(action: "source_removed").sole
    acting_as(:owner) { removal.undo }
    assert_equal "o canal dos sócios", Source.find(source.id).target

    acting_as(:owner) { Source.find(source.id).remove }
    old = Event.where(action: "source_removed").order(:id).last
    state = old.particulars.fetch("source").except("target")
    old.define_singleton_method(:particulars) { super().merge("source" => state) }
    acting_as(:owner) { old.undo }
    assert_nil Source.find(source.id).target
  end

  test "is his alone: relayed yes, an agent alone sent to him, an unattended run refused, an undo of it too" do
    source = add("socios", target: "o canal dos sócios")
    revise source, target: "o canal da obra"
    event = source.events.order(:id).last

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |voice, refusal|
      assert_no_difference(-> { Event.count }) do
        assert_raises(refusal, voice.to_s) { acting_as(voice) { Source.find(source.id).revise(target: "tudo") } }
        assert_raises(refusal, voice.to_s) { acting_as(voice) { event.undo } }
      end
    end
    assert_equal "o canal da obra", source.reload.target
    Current.set(presence: "agent", actor_name: "claude-code", quote: "lê o canal dos sócios") { source.revise(target: "o canal dos sócios") }
    assert_equal "o canal dos sócios", source.reload.target
  end

  test "is asked for where only he can say it: not of a watched document, nor of a repository" do
    turn_on "google"
    doc = acting_as(:owner) { Source.add(kind: "drive-doc", key: "receita-do-pao") }
    repository = acting_as(:owner) { Source.add(kind: "github", key: "forno-site-demo") }

    assert_equal [ true, false, false, false ], [ add("obra"), add("socios", target: "o canal"), doc, repository ].map(&:untold?)
    assert_predicate Source.new(kind: "balcao", key: "caderno"), :untold?, "a kind that is gone"
  end

  test "stays, is edited and comes back while its extension is off, and when its kind is gone" do
    source = add("socios", target: "o canal dos sócios")
    Extension.find_by!(name: "slack").update!(enabled: false)
    revise source, target: "o canal da obra"
    source.update_columns(kind: "balcao")
    source = Source.find(source.id)
    revise source, target: "o caderno da loja"
    acting_as(:owner) { source.remove }
    acting_as(:owner) { Event.where(action: "source_removed").sole.undo }
    assert_equal [ "balcao", "o caderno da loja" ], Source.find(source.id).then { [ it.kind, it.target ] }
  end

  # A restore's mark of a source, left before `target` was among its settings, is still of that source as it was.
  test "takes a source that never said it for the one an earlier restore left" do
    side = Backup::Restore::Side
    add "socios"
    row = side.live.openings.fetch("source:slack/socios")
    assert_equal [ true, nil ], [ row.key?("target"), row["target"] ]
    earlier = side.mark_of(row.except("target"))

    assert_includes side.marks_of(row), earlier
    assert_not_includes side.marks_of(row.merge("target" => "o canal")), earlier, "he said it since"
    assert_equal [ side.mark_of(nil) ], side.marks_of(nil)
  end

  private
    def add(key, **) = acting_as(:owner) { Source.add(kind: "slack", key:, **) }
    def revise(source, **) = acting_as(:owner) { source.revise(**) }
end
