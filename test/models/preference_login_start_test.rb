require "test_helper"
require_relative "../support/login_service"

# "Iniciar o Brain com o sistema" (P8-04f, ADR-0031): the owner's in person, recorded, undone from the history, and refused
# where no login opens this Brain.
class PreferenceLoginStartTest < ActiveSupport::TestCase
  setup do
    @service = LoginService.new(@health_machine.data_dir.join("home"))
    @health_machine.login_start = @service.login_start
  end

  test "records the change, and its undo puts it back" do
    set false
    event = Event.where(action: "preference_login_start_changed").sole
    assert_equal({ "before" => true, "after" => false }, event.particulars)
    assert_equal [ false, false ], [ @service.login_start.on?, @service.opens_at_login ]

    acting_as(:owner) { event.undo }
    assert_equal [ true, true ], [ @service.login_start.on?, @service.opens_at_login ]
  end

  test "records nothing for a change that changes nothing" do
    set true
    assert_empty Event.where(action: "preference_login_start_changed")
    assert_empty @service.changes
  end

  test "refuses every voice but the owner's own, for the change and for its undo" do
    set false
    event = Event.where(action: "preference_login_start_changed").sole

    %i[ relay agent unattended system ].each do |who|
      assert_raises(Brain::Error, who.to_s) { set true, as: who }
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { event.undo } }
    end
    assert_equal [ false, 1 ], [ @service.login_start.on?, @service.changes.size ]
  end

  test "changes nothing and records nothing where no login opens this Brain, or the system refuses" do
    @service.refuses = true
    assert_match(/nada mudou/, assert_raises(Brain::Error) { set false }.message)

    @service.refuses = false
    @service.instance.launchd_plist.delete
    [ @service.login_start, nil ].each do |login_start|
      @health_machine.login_start = login_start
      assert_match(/abra pelo ícone/, assert_raises(Brain::Error) { set false }.message)
    end
    assert_empty Event.where(action: "preference_login_start_changed")
    assert @service.login_start.on?
    assert @service.opens_at_login
  end

  private
    def set(on, as: :owner) = acting_as(as) { Preference.current.set_login_start(on) }
end
