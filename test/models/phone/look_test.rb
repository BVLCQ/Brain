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
    just_before(Batches::PhoneWay, :title) { raise "sem nome" }
    assert_nil Phone::Look.title_of("batches")
  end

  test "an answer that fails or cannot be read is one Brain does not know, never one that is ready" do
    [ ->(_) { raise "a praça não respondeu" }, ->(_) { raise Timeout::Error }, "pronta", { said: "" }, { said: 7 }, { said: "x" * 601 }, { estado: "pronta" }, { problem: { title: "Sem texto" } },
      { problem: PROBLEM.merge(step: "phone") }, { problem: PROBLEM.merge(open: { label: "x", url: "javascript:alert(1)" }) }, { problem: PROBLEM.merge(open: { label: "x", url: "http://praca-demo.example" }) },
      { problem: PROBLEM.merge(open: { label: "x", url: "//praca-demo.example" }) }, { problem: PROBLEM.merge(open: { label: "x", url: "https://voce@praca-demo.example" }) },
      { problem: PROBLEM.merge(open: { label: "", url: "/x" }) }, { accept: ACCEPT.except(:what) }, { notices: "x" } ].each do |said|
      Batches::PhoneWay.says = said
      look = nil
      assert_error_reported { look = Phone::Look.of("batches") }
      assert_equal [ "way", I18n.t("phones.look.unknown") ], [ look.problem.step, look.problem.title ], said.inspect
    end
  end

  test "the way opens with no problem, and with what he has to accept accepted" do
    Batches::PhoneWay.says = { problem: PROBLEM }
    refused = assert_raises(Brain::Error::Validation) { open_way }
    assert_equal PROBLEM[:title], refused.message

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
    assert_raises(Brain::Error::Validation) { open_way }
    assert_equal "batches", Phone::Way.open.extension, "the one that was on stays"
  end
end
