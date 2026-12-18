require "test_helper"

# The profile stays curated (C-10): the owner edits it, an agent alone proposes and the owner applies or discards, and
# every change has its undo.
class ProfileTest < ActiveSupport::TestCase
  setup do
    @profile = acting_as(:owner) { Profile.current.revise(name: "Você (demo)", role: "sócio-padeiro") }
  end

  test "creates the profile with the owner's first edit, and records it as irreversible, with its reason" do
    assert_equal [ "Você (demo)", "sócio-padeiro" ], [ @profile.name, @profile.role ]
    event = @profile.events.sole
    assert_equal "profile_created", event.action
    assert_equal({ "name" => "Você (demo)", "role" => "sócio-padeiro" }, event.particulars["after"])

    assert_equal :irreversible, event.undo_state
    assert_match "sempre tem um nome", event.irreversible_reason
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { event.undo } }
    assert_equal "Você (demo)", @profile.reload.name
  end

  test "changes only what it is given, clears a blank field, never the name, and records nothing when nothing changed" do
    acting_as(:owner) { @profile.revise(role: "", about: "Padeiro.\nSócio.") }
    assert_nil @profile.reload.role
    assert_equal "Padeiro.\nSócio.", @profile.about

    assert_no_difference -> { Event.count } do
      acting_as(:owner) { @profile.revise(about: "Padeiro.\nSócio.") }
    end

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { @profile.revise(name: "  \u0085 ") } }
    assert_equal "name", error.details[:field]
    assert_equal "Você (demo)", @profile.reload.name
  end

  test "keeps one line in the name, role and e-mail, and the about text's own lines, trimmed of every kind of space" do
    acting_as(:owner) { @profile.revise(name: "Você (demo)", role: "\u0085sócio padeiro ", about: " Padeiro.\nSócio. ") }

    assert_equal [ "Você (demo)", "sócio padeiro", "Padeiro.\nSócio." ], [ @profile.name, @profile.role, @profile.about ]
  end

  test "lets the owner and an agent relaying him edit, sends an agent alone to the owner and refuses an unattended run" do
    acting_as(:relay) { @profile.revise(role: "padeiro-chefe", prov: "declarado", source: "chat") }
    assert_equal "padeiro-chefe", @profile.reload.role

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { @profile.revise(role: "outro", prov: "observado", source: "SRC-0001") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { @profile.revise(role: "outro", prov: "observado", source: "SRC-0001") } }
    assert_equal "padeiro-chefe", @profile.reload.role
  end

  test "undoes an edit back to what it was" do
    acting_as(:owner) { @profile.revise(role: "padeiro-chefe") }
    acting_as(:owner) { @profile.events.where(action: "profile_revised").last.undo }

    assert_equal "sócio-padeiro", @profile.reload.role
  end

  test "keeps an agent's proposal with its source, changes nothing, and replaces one still waiting" do
    acting_as(:agent) { @profile.propose(role: "sócio-padeiro e responsável pela expansão", about: "Cuida do segundo ponto.", prov: "doc", source: "SRC-0901") }

    @profile.reload
    assert_equal "sócio-padeiro", @profile.role
    assert_equal({ "role" => "sócio-padeiro e responsável pela expansão", "about" => "Cuida do segundo ponto." }, @profile.proposal["changes"])
    assert_equal [ "doc", "SRC-0901", "claude-code" ], @profile.proposal.values_at("prov", "source", "by")
    assert_equal({ "role" => [ "sócio-padeiro", "sócio-padeiro e responsável pela expansão" ], "about" => [ nil, "Cuida do segundo ponto." ] }, @profile.proposed_changes)

    acting_as(:agent) { @profile.propose(role: "sócio", prov: "doc", source: "SRC-0902") }
    assert_equal({ "role" => "sócio" }, @profile.reload.proposal["changes"])
    assert_equal({ "role" => "sócio-padeiro e responsável pela expansão", "about" => "Cuida do segundo ponto." },
      Event.where(action: "profile_proposed").last.particulars.dig("replaced", "changes"))
  end

  test "refuses a proposal with no source from an agent, one that changes nothing, one that clears the name, and one before the profile exists" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { @profile.propose(role: "outro", prov: "doc") } }
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { @profile.propose(role: " sócio-padeiro ", prov: "doc", source: "SRC-0901") } }
    assert_match "não muda nada", error.message
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { @profile.propose(name: " ", prov: "doc", source: "SRC-0901") } }

    Profile.delete_all
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { Profile.current.propose(role: "sócio", prov: "doc", source: "SRC-0901") } }
    assert_match "ainda não escreveu", error.message
  end

  test "applies the proposal as the owner's act, and its undo puts the fields and the proposal back" do
    acting_as(:agent) { @profile.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { @profile.reload.apply_proposal(prov: "observado") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { @profile.reload.apply_proposal(prov: "observado") } }

    acting_as(:owner) { @profile.reload.apply_proposal }
    assert_equal [ "sócio e chef", nil ], [ @profile.reload.role, @profile.proposal ]
    event = Event.where(action: "profile_proposal_applied").sole
    assert_equal [ { "role" => "sócio-padeiro" }, { "role" => "sócio e chef" } ], event.particulars.values_at("before", "after")

    acting_as(:owner) { event.undo }
    assert_equal "sócio-padeiro", @profile.reload.role
    assert_equal({ "role" => "sócio e chef" }, @profile.proposal["changes"])
  end

  test "records the undone apply as its own act, whose undo applies the proposal again and clears it" do
    acting_as(:agent) { @profile.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }
    acting_as(:owner) { @profile.reload.apply_proposal }
    acting_as(:owner) { Event.where(action: "profile_proposal_applied").sole.undo }

    unapplied = Event.where(action: "profile_proposal_unapplied").sole
    assert_equal [ "sócio-padeiro", { "role" => "sócio e chef" } ], [ @profile.reload.role, @profile.proposal["changes"] ]

    acting_as(:owner) { unapplied.undo }
    assert_equal [ "sócio e chef", nil ], [ @profile.reload.role, @profile.proposal ]
  end

  test "discards the proposal as the owner's act, and its undo makes it wait again" do
    acting_as(:agent) { @profile.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }
    acting_as(:relay) { @profile.reload.discard_proposal }

    assert_nil @profile.reload.proposal
    assert_equal "sócio-padeiro", @profile.role

    acting_as(:owner) { Event.where(action: "profile_proposal_discarded").sole.undo }
    assert_equal({ "role" => "sócio e chef" }, @profile.reload.proposal["changes"])
    assert_equal "profile_proposal_restored", Event.last.action
  end

  test "refuses to apply or discard when nothing waits" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { @profile.apply_proposal } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { @profile.discard_proposal } }
  end
end
