require "test_helper"

# The hosted decider in `hindsight` (P5-08, G-08, H-07): two wires, Brain 2's `/v1/systemone` (Hindsight's inference
# cloud and Typesafe) and OpenAI's chat completions, each reached through the extension bridge as `memory.decider`, with
# the slot's key put in by the Core. The fake decider answers yes, no or something malformed; WebMock stands in for a
# decider that is down.
class Hindsight::DeciderTest < ActiveSupport::TestCase
  include DeciderLock
  KEY = "chave-decisor-demo-0003"
  CONSENT = "2026-12-14T10:00:00-03:00"
  SYSTEMONE = "https://inference.hindsight.vectorize.io/v1/systemone"
  TYPESAFE = "https://api.typesafe.ai/v1/systemone"
  OPENAI = "https://api.openai.com/v1/chat/completions"

  MemoryProvider = Brain::Extensions::MemoryProvider

  # A `/v1/systemone` server: it checks the key, and answers each question it was asked with `answer`, or with
  # something that is not JSON. It may carry a `usage` block, as the wires do.
  class FakeSystemOne
    attr_accessor :answer, :usage
    attr_reader :requests

    def initialize(answer, key: KEY)
      @answer = answer
      @key = key
      @requests = []
    end

    def call(env)
      request = Rack::Request.new(env)
      body = JSON.parse(request.body.read)
      @requests << { path: request.path_info, url: request.url, authorization: request.env["HTTP_AUTHORIZATION"], body: }

      if env["HTTP_AUTHORIZATION"] != "Bearer #{@key}"
        [ 401, { "content-type" => "application/json" }, [ JSON.generate(detail: "invalid key") ] ]
      elsif answer == :malformed
        [ 200, { "content-type" => "text/html" }, [ "<html>manutenção</html>" ] ]
      else
        payload = { answers: body.fetch("questions").transform_values { answer } }
        payload[:usage] = usage if usage
        [ 200, { "content-type" => "application/json" }, [ JSON.generate(payload) ] ]
      end
    end
  end

  setup do
    extensions(:hindsight).update!(enabled: true)
    @memory = MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => CONSENT })
    Credential.create!(key: "memory.decider", value: KEY)
  end

  test "is declared in the manifest, and answers for the provider" do
    manifest = Brain::Extensions.registry.manifest("hindsight")

    assert_includes manifest.capabilities, MemoryProvider::DECIDE_CAPABILITY
    assert_includes manifest.outbound, "memory.decider"
    fake = mount(SYSTEMONE, answer: { answer: "yes", reason: "mesma vistoria" })
    assert_equal "yes", Hindsight::Provider.decide(question("hindsight")).answer
    assert_equal 1, fake.requests.size
  end

  test "asks the systemone wire about the two tasks, with the key in the header only, and reads a yes" do
    fake = mount(SYSTEMONE, answer: { answer: "yes", reason: "mesma vistoria do forno" })

    verdict = Hindsight::Decider.new.decide(question("hindsight"))

    assert_equal MemoryProvider::Verdict.new(answer: "yes", reason: "mesma vistoria do forno", provider: "hindsight", model: "hs-decide-1-flash"), verdict
    sent = fake.requests.sole
    assert_equal [ "/v1/systemone", "Bearer #{KEY}", "hs-decide-1-flash" ], [ sent[:path], sent[:authorization], sent[:body]["model"] ]
    assert_equal %w[ same_task ], sent[:body]["questions"].keys
    [ "TASK-0901", "Conferir o forno a lenha", "heitor-demo", "TASK-0902", "Encomendar o forno novo" ].each { assert_includes sent[:body]["state"], it }
    assert_not_includes sent[:url], KEY
    assert_not_includes sent[:body].to_json, KEY
    assert_equal [ [ "memory.decider", "inference.hindsight.vectorize.io", true, "owner_text" ] ],
      EgressEntry.pluck(:purpose, :host, :allowed, :payload_class)
  end

  test "reads a no with its reason, and the plain answers a decider may give" do
    fake = mount(SYSTEMONE, answer: { answer: "no", reason: "uma é vistoria, a outra é compra" })
    verdict = Hindsight::Decider.new.decide(question("hindsight"))
    assert_equal [ "no", "uma é vistoria, a outra é compra" ], [ verdict.answer, verdict.reason ]

    { true => "yes", false => "no", "yes" => "yes", "No" => "no", "sim" => "yes", "não" => "no", { "value" => true } => "yes" }.each do |answer, expected|
      fake.answer = answer
      assert_equal expected, Hindsight::Decider.new.decide(question("hindsight")).answer, answer.inspect
    end
  end

  test "carries the tokens the wire gives, on either spelling, and none when it gives no usage" do
    fake = mount(SYSTEMONE, answer: { answer: "yes" }).tap { it.usage = { input_tokens: 11, output_tokens: 3 } }
    verdict = Hindsight::Decider.new.decide(question("hindsight"))
    assert_equal [ 11, 3 ], [ verdict.input_tokens, verdict.output_tokens ]

    fake.usage = { prompt_tokens: 950, completion_tokens: 40 }
    verdict = Hindsight::Decider.new.decide(question("hindsight"))
    assert_equal [ 950, 40 ], [ verdict.input_tokens, verdict.output_tokens ], "OpenAI's spelling is read the same"

    fake.usage = nil
    assert_nil Hindsight::Decider.new.decide(question("hindsight")).input_tokens, "a wire that gives no usage answers none"

    # A block is usage only when both sides are non-negative integers and at least one counted something:
    # anything else vouches for nothing readable, and answers none — never a guessed zero priced free.
    fake.usage = { prompt_tokens: 0, completion_tokens: 0 }
    verdict = Hindsight::Decider.new.decide(question("hindsight"))
    assert_nil verdict.input_tokens, "a zero-zero block counted nothing readable"
    assert_nil verdict.output_tokens

    fake.usage = { prompt_tokens: -5, completion_tokens: 40 }
    verdict = Hindsight::Decider.new.decide(question("hindsight"))
    assert_nil verdict.input_tokens, "a negative is no count"
    assert_nil verdict.output_tokens

    fake.usage = { prompt_tokens: 700, completion_tokens: nil }
    assert_nil Hindsight::Decider.new.decide(question("hindsight")).output_tokens, "a one-sided block is none"

    fake.usage = { prompt_tokens: "700", completion_tokens: 25.5 }
    verdict = Hindsight::Decider.new.decide(question("hindsight"))
    assert_nil verdict.input_tokens, "a word is not a count, and is never read by to_i as 700"
    assert_nil verdict.output_tokens, "a fraction is not a count"

    @memory.update!(providers: { "decider" => "openai" })
    stub_request(:post, OPENAI).to_return(body: JSON.generate(
      choices: [ { index: 0, message: { role: "assistant", content: JSON.generate(answer: "no") } } ],
      usage: { prompt_tokens: 700, completion_tokens: 25 }))

    verdict = Hindsight::Decider.new.decide(question("openai"))
    assert_equal [ 700, 25 ], [ verdict.input_tokens, verdict.output_tokens ]
  end

  test "asks Typesafe on the same wire, at its own host" do
    @memory.update!(providers: { "decider" => "typesafe" })
    fake = mount(TYPESAFE, answer: { answer: "no", reason: "pessoas diferentes" })

    verdict = Hindsight::Decider.new.decide(question("typesafe"))

    assert_equal [ "no", "typesafe", "jev-latest" ], [ verdict.answer, verdict.provider, verdict.model ]
    assert_equal "jev-latest", fake.requests.sole[:body]["model"]
  end

  # The local decider (P5-08 part 2): the same wire, at the loopback address the Core puts in the Slot, with Brain's own
  # key for it, never the hosted vendor's.
  test "asks the local decider on the systemone wire, at the address the Core gives it" do
    pin_decider_lock
    @memory.update!(providers: { "decider" => "local" }, consents: {})
    machine = FakeRuntimeMachine.new.decider_installed!
    Memory::Runtime.machine = machine
    fake = FakeSystemOne.new({ answer: "yes", reason: "o mesmo forno" }, key: DeciderLock::KEY).tap { stub_request(:post, "http://127.0.0.1:8870/v1/systemone").to_rack(it) }
    local = question("local").then { it.with(slot: it.slot.with(base_url: "http://127.0.0.1:8870", local: true)) }

    verdict = Hindsight::Decider.new.decide(local)

    assert_equal [ "yes", "local", "hs-decide-1-flash" ], [ verdict.answer, verdict.provider, verdict.model ]
    assert_equal [ "/v1/systemone", "hs-decide-1-flash" ], [ fake.requests.sole[:path], fake.requests.sole[:body]["model"] ]
    assert_equal [ [ "memory.decider", "127.0.0.1", "local" ] ], EgressEntry.pluck(:purpose, :host, :classification)
  ensure
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(machine.data_dir) if machine
  end

  test "speaks the openai wire, asking for a JSON answer" do
    @memory.update!(providers: { "decider" => "openai" })
    sent = stub_request(:post, OPENAI).with(headers: { "Authorization" => "Bearer #{KEY}" })
      .to_return(body: completion(JSON.generate(answer: "yes", reason: "mesmo forno")))

    verdict = Hindsight::Decider.new.decide(question("openai"))

    assert_equal MemoryProvider::Verdict.new(answer: "yes", reason: "mesmo forno", provider: "openai", model: "gpt-6-luna"), verdict
    assert_requested sent
    assert_requested :post, OPENAI do |request|
      body = JSON.parse(request.body)
      body["model"] == "gpt-6-luna" && body.dig("response_format", "type") == "json_object" &&
        body["messages"].map { it["content"] }.join.include?("TASK-0901") && !request.body.include?(KEY)
    end
  end

  test "raises Unavailable on an answer that is no yes or no, and says so" do
    fake = mount(SYSTEMONE, answer: :malformed)
    [ :malformed, nil, "talvez", { "reason" => "sem resposta" }, [ "yes" ] ].each do |answer|
      fake.answer = answer
      error = assert_raises(MemoryProvider::Unavailable, answer.inspect) { Hindsight::Decider.new.decide(question("hindsight")) }
      assert_match "decisor", error.message
    end

    @memory.update!(providers: { "decider" => "openai" })
    [ completion("não é json"), JSON.generate(choices: []), "<html>" ].each do |body|
      stub_request(:post, OPENAI).to_return(body:)
      assert_raises(MemoryProvider::Unavailable, body) { Hindsight::Decider.new.decide(question("openai")) }
    end
  end

  test "raises Unavailable when the decider is down or refuses the call, never echoing the key" do
    [ ->(stub) { stub.to_raise(Errno::ECONNREFUSED) }, ->(stub) { stub.to_timeout },
      ->(stub) { stub.to_return(status: 500, body: JSON.generate(detail: "Bearer #{KEY} recusada")) },
      ->(stub) { stub.to_return(status: 401, body: "{}") } ].each do |down|
      down.(stub_request(:post, SYSTEMONE))

      error = assert_raises(MemoryProvider::Unavailable) { Hindsight::Decider.new.decide(question("hindsight")) }
      assert_match "decisor", error.message
      assert_not_includes error.message, KEY
    end
  end

  test "sends nothing without the owner's consent to the hosted decider" do
    @memory.update!(consents: {})
    stub_request(:any, /.*/)

    assert_raises(Outbound::Refused) { Hindsight::Decider.new.decide(question("hindsight")) }
    assert_not_requested :any, /.*/
  end

  test "keeps the key out of every URL and off every command line" do
    code = Rails.root.join("extensions/hindsight/app/models/hindsight/decider.rb").readlines.reject { it.lstrip.start_with?("#") }.join

    assert_no_match(/\b(?:Kernel|Open3|Process|IO|spawn|popen|exec)\b|`|%x|(?<!")\bsystem\b(?!")/, code)
    assert_no_match(/\b(?:Credential|ENV)\b|Authorization/, code)
  end

  private
    def mount(url, answer:)
      FakeSystemOne.new(answer).tap { stub_request(:post, url).to_rack(it) }
    end

    def completion(content)
      JSON.generate(choices: [ { index: 0, message: { role: "assistant", content: } } ])
    end

    def question(provider)
      vendor = MemorySetup::Catalog.vendor("decider", provider)

      MemoryProvider::Question.new(kind: "same_task", subjects: [
        MemoryProvider::Subject.new(code: "TASK-0901", title: "Conferir o forno a lenha", people: %w[ heitor-demo ]),
        MemoryProvider::Subject.new(code: "TASK-0902", title: "Encomendar o forno novo", people: [])
      ], slot: MemoryProvider::Slot.new(provider:, base_url: vendor.base_url, model: vendor.model, local: false))
    end
end
