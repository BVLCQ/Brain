require "test_helper"
require "support/phone_door"

# How a way stands, in its extension's words, read strictly (Phone::Look): what cannot be read is never "pronto", and opens nothing.
class Phone::LookTest < ActiveSupport::TestCase
  include DiskFixtures, PhoneDoor

  PROBLEM = { step: "address", title: "Ligue o endereço seguro", text: "Uma vez, no site da praça.", open: { label: "Abrir o site", url: "https://praca-demo.example/https" }, again: "Já liguei" }.freeze
  ACCEPT = { title: "O nome vira público", text: "Qualquer pessoa lê a lista.", what: "padaria-demo", label: "Tudo bem" }.freeze

  test "a way with nothing to say has nothing against it" do
    look = Phone::Look.of("batches")
    assert_equal [ nil, nil, nil, [] ], [ look.said, look.problem, look.accept, look.notices ]
    assert look.accepted?
  end

  test "says what the extension says, asked as the extension, with the phone's port, and with nothing written" do
    asked = nil
    Batches::PhoneWay.says = ->(port) do
      asked = [ port, Current.acting_extension ]
      { said: "ligada, com a sua conta", problem: PROBLEM, accept: ACCEPT, notices: [ { text: "Um caminho por vez.", open: { label: "Agentes", url: "/configuracoes/agentes" } } ] }
    end
    look = Phone::Look.of("batches")

    assert_equal [ PORT, "batches" ], asked
    assert_equal "ligada, com a sua conta", look.said
    assert_equal [ "address", "Já liguei", "https://praca-demo.example/https", true ], [ look.problem.step, look.problem.again, look.problem.open.url, look.problem.open.outside? ]
    assert_equal [ "padaria-demo", "Um caminho por vez.", false ], [ look.accept.what, look.notices.sole.text, look.notices.sole.open.outside? ]

    Batches::PhoneWay.says = ->(_) { Preference.current.update!(theme: "brain") && {} }
    assert_equal I18n.t("phones.look.unknown"), Phone::Look.of("batches").problem.title
  end

  test "its step has the name it gives, or none" do
    assert_nil Phone::Look.title_of("batches")
    Batches::PhoneWay.title = "Praça  neste computador"
    assert_equal "Praça neste computador", Phone::Look.title_of("batches")
    Batches::PhoneWay.title = "Praça " * 40
    assert_equal ("Praça " * 40).first(80), Phone::Look.title_of("batches")
    Batches::PhoneWay.title = "Praça"
    just_before(Batches::PhoneWay, :title) { raise "sem nome" }
    assert_nil Phone::Look.title_of("batches")
  end

  test "an answer that fails or cannot be read is one Brain does not know, never one that is ready" do
    [ ->(_) { nil }, ->(_) { [] }, ->(_) { raise NotImplementedError }, ->(_) { raise SystemStackError }, ->(_) { raise "a praça não respondeu" }, ->(_) { raise Timeout::Error }, "pronta", { said: "" }, { said: 7 }, { said: "x" * 601 }, { estado: "pronta" }, { problem: { title: "Sem texto" } },
      { problem: PROBLEM.merge(step: "phone") }, { problem: PROBLEM.merge(open: { label: "x", url: "javascript:alert(1)" }) }, { problem: PROBLEM.merge(open: { label: "x", url: "http://praca-demo.example" }) },
      { problem: PROBLEM.merge(open: { label: "x", url: "//praca-demo.example" }) }, { problem: PROBLEM.merge(open: { label: "x", url: "https://voce@praca-demo.example" }) },
      { problem: PROBLEM.merge(open: { label: "", url: "/x" }) }, { accept: ACCEPT.except(:what) }, { accept: ACCEPT.merge(what: nil) }, { accept: ACCEPT.merge(label: nil) }, { problem: PROBLEM.merge(title: nil) }, { problem: PROBLEM.merge(text: nil) },
      { problem: PROBLEM.merge(open: { label: nil, url: "/x" }) }, { problem: false }, { notices: [ { text: nil } ] }, { notices: "x" } ].each do |said|
      Batches::PhoneWay.says = said
      look = nil
      assert_error_reported(Exception) { look = Phone::Look.of("batches") }
      assert_equal [ "way", I18n.t("phones.look.unknown") ], [ look.problem.step, look.problem.title ], said.inspect
    end
  end

  test "the way opens with no problem, and with what he has to accept accepted" do
    Batches::PhoneWay.says = { problem: PROBLEM }
    refused = assert_raises(Brain::Error::Validation) { open_way }
    assert_equal I18n.t("phones.refusals.problem"), refused.message, "a sentence of Brain's, never one of the extension's"

    Batches::PhoneWay.says = { accept: ACCEPT }
    [ nil, "", "outro-demo" ].each { |accepted| assert_raises(Brain::Error::Validation, accepted.inspect) { in_person { Phone::Way.turn_on("batches", accepted:) } } }
    assert_empty Batches::PhoneWay.calls, "the extension was asked for nothing"

    in_person { Phone::Way.turn_on("batches", accepted: "padaria-demo") }
    assert_equal "padaria-demo", Event.find_by!(action: "extension_phone_way_opened").particulars["accepted"]
  end

  test "what he accepted stands for the next time, until it changes" do
    Batches::PhoneWay.says = { accept: ACCEPT }
    in_person { Phone::Way.turn_on("batches", accepted: "padaria-demo") }
    in_person { Phone::Way.turn_off }
    Batches::PhoneWay.says = nil
    open_way
    in_person { Phone::Way.turn_off }
    Batches::PhoneWay.says = { accept: ACCEPT }
    assert open_way, "a time with nothing to accept took nothing back"

    Batches::PhoneWay.says = { accept: ACCEPT.merge(what: "padaria-nova-demo") }
    assert_equal ORIGIN, open_way.origin, "one that is on stays as it is"
    assert_equal 3, Batches::PhoneWay.calls.count { it.first == :on }
    in_person { Phone::Way.turn_off }
    assert_raises(Brain::Error::Validation) { open_way }

    in_person { Phone::Way.turn_on("batches", accepted: "padaria-nova-demo") }
    in_person { Phone::Way.turn_off }
    Batches::PhoneWay.says = { accept: ACCEPT }
    assert_raises(Brain::Error::Validation, "the last it is, and not one of long ago") { open_way }
  end

  # The reviewer's `title` let the phone that waited in, by the page being drawn alone.
  test "whatever the way is asked, it speaks for itself, with no press of his, and writes nothing" do
    open_way
    _, device = pair
    heard = []
    tries = ->(*) do
      heard << [ Current.voice, Current.via, Current.letting_in, ActiveRecord::Base.current_preventing_writes ]
      begin
        device.let_in(number: device.number)
      rescue Brain::Error::ForbiddenPresence
        device.update_columns(status: "autorizado")
      end
    end

    in_person do
      Current.set(letting_in: device.id) do
        Batches::PhoneWay.says = tries
        assert_error_reported(ActiveRecord::ReadOnlyError) { Phone::Look.of("batches") }
        assert_error_reported(ActiveRecord::ReadOnlyError) { Phone::Look.now("batches") }
        Batches::PhoneWay.title = "Praça"
        just_before(Batches::PhoneWay, :title, &tries)
        assert_error_reported(ActiveRecord::ReadOnlyError) { assert_nil Phone::Look.title_of("batches") }
        just_before(Batches::PhoneWay, :refuses, &tries)
        assert_raises(ActiveRecord::ReadOnlyError) { Phone::Way.open.refuses }
      end
    end
    assert_equal [ [ "extension", nil, nil, true ] ] * 4, heard
    assert_equal "pareando", device.reload.status
  end

  test "pages share one answer for a few seconds, and the press that opens the door asks again" do
    asked = 0
    Batches::PhoneWay.says = ->(_) { (asked += 1) && {} }
    3.times { Phone::Look.of("batches") }
    assert_equal 1, asked
    open_way
    assert_equal 2, asked
    Phone::Look.of("batches")
    assert_equal 3, asked, "what a page was told before the way opened is over"

    pages = Phone::Look::Asked::SHARED.fetch([ "batches", :look ])
    pages.instance_variable_set(:@ended, pages.instance_variable_get(:@ended) - Phone::Look::Asked::GOOD_FOR)
    Phone::Look.of("batches")
    assert_equal 4, asked
  end

  test "a way that never answers holds a page for a moment, two pages at most, and never opens" do
    asked, gate = Concurrent::AtomicFixnum.new, Queue.new
    Batches::PhoneWay.says = ->(_) { asked.increment && gate.pop && {} }
    Batches::PhoneWay.title = "Praça"
    just_before(Batches::PhoneWay, :title) { gate.pop }
    stub_const(Phone::Look::Asked, :LIMIT, 0.6) do
      took = Array.new(4) { |page| Thread.new { seconds { page.even? ? Phone::Look.title_of("batches") : Phone::Look.of("batches") } } }.map(&:value).sort
      assert_equal 1, asked.value
      assert_operator took[1], :<, 0.4, "two of the four waited: #{took}"
      assert_operator took.last, :<, 2
      assert_operator seconds { assert_equal I18n.t("phones.look.unknown"), Phone::Look.of("batches").problem.title }, :<, 0.4, "out of time once is out of time for the next page"
      assert_equal 2, Phone::Look::Asked::SEATS.available_permits

      2.times { assert_raises(Brain::Error::Validation) { open_way } }
      assert_equal 2, asked.value, "a second press leaves no second thread"
    end
    assert_nil Phone::Way.open
  ensure
    3.times { gate << true }
  end

  private
    def seconds
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      yield
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    end
end
