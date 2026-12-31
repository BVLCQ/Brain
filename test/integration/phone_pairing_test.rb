require "test_helper"
require "support/phone_door"

# The pairing from end to end, on both screens (ADR-0035 item 7), and what is left of a code.
class PhonePairingTest < ActionDispatch::IntegrationTest
  include PhoneDoor

  setup do
    open_way
    get dev_session_path
  end

  test "both screens show the same number, and only Autorizar at the computer lets the phone in" do
    code = new_code
    assert_dom "#address", "#{HOST}/celular"
    assert_equal "no-store", response.headers["cache-control"]
    assert_match "location.hash", door("GET", "/celular").body

    answer = door("POST", "/celular", params: { code: })
    assert_equal [ 303, "#{ORIGIN}/celular" ], [ answer.status, answer["location"] ]
    secret = secret_in(answer)
    number = Nokogiri::HTML5(door("GET", "/celular", cookie: secret).body).at("#number").text
    assert_equal 303, door("GET", "/", cookie: secret).status, "nothing yet"

    get settings_phones_path
    assert_dom "#number", number
    post settings_phones_authorization_path, params: { id: Device.waiting.id, number: }
    follow_redirect!
    assert_match "iPhone autorizado.", response.body

    assert_equal [ 303, "#{ORIGIN}/" ], door("GET", "/celular", cookie: secret).then { [ it.status, it["location"] ] }
    assert_match "Início", door("GET", "/", cookie: secret).body
  end

  test "Não é o meu ends the pairing, and the phone is back at the field" do
    secret = secret_in(door("POST", "/celular", params: { code: new_code }))
    delete settings_phones_pairing_path, params: { id: Device.waiting.id, refused: 1 }

    assert_empty Device.all
    answer = door("GET", "/celular", cookie: secret)
    assert_match "name=\"code\"", answer.body
    assert_match(/max-age=0/, answer["set-cookie"])
  end

  test "a code that met the door's \"ask again\" is offered again by its page, and never in the address" do
    body = door("GET", "/celular").body
    assert_match(/addEventListener\("submit", \(\) => sessionStorage\.setItem\("code"/, body)
    assert_match "requestSubmit", body
    assert_match %(method="post"), body
    offered = door("GET", "/celular", cookie: secret_in(door("POST", "/celular", params: { code: new_code }))).body
    assert_match %(sessionStorage.removeItem("code")), offered, "the number's page forgets it"
  end

  test "the computer's page says why the code is gone, until he asks for another" do
    new_code
    5.times { Device.offer("ZZZZZZZZ") }
    get settings_phones_path
    assert_dom "#ended", /digitado errado cinco vezes.*outro aparelho/
    assert_dom "#code", count: 0
    assert_dom "[data-controller=update-job]", count: 0

    new_code
    assert_dom "#ended", count: 0
    travel 2.minutes + 1.second
    get settings_phones_path
    assert_dom "#ended", /os dois minutos passaram/
    travel 10.minutes
    get settings_phones_path
    assert_dom "#ended", count: 0
    assert_dom "button", text: "Autorizar um celular"
  end

  test "every code that is not good gets the same words" do
    new_code
    wrong = door("POST", "/celular", params: { code: "ZZZZZZZZ" })
    Device.forget_pairing
    none = door("POST", "/celular", params: { code: "ZZZZZZZZ" })

    assert_equal 422, wrong.status
    assert_match(/<p id="problem" role="alert">/, wrong.body)
    assert_match(/<input[^>]*aria-describedby="problem how"[^>]*aria-invalid="true"|<input[^>]*aria-invalid="true"[^>]*aria-describedby="problem how"/, wrong.body)
    assert_nil wrong["set-cookie"]
    assert_equal(*[ wrong, none ].map { it.body.gsub(/nonce="[^"]+"/, "") })
    assert_equal 422, door("POST", "/celular", params: { code: { a: "1" } }).status
  end

  test "ten offers a minute for the whole door, whoever makes them" do
    freeze_time
    statuses = Array.new(11) { |n| door("POST", "/celular", REMOTE_ADDR: "127.0.0.#{n + 1}", params: { code: "ZZZZZZZZ" }).status }

    assert_equal [ 422 ] * 10 + [ 429 ], statuses
    travel 61.seconds
    assert_equal 422, door("POST", "/celular", params: { code: "ZZZZZZZZ" }).status
  end

  test "the code, the cookie and their digests are in no log, event, run, address or error page" do
    log = StringIO.new
    broadcast = ActiveSupport::Logger.new(log).tap { Rails.logger.broadcast_to(it) }
    code = new_code
    refused = door("POST", "/celular", params: { code: "ZZZZZZZZ" })
    answer = door("POST", "/celular", params: { code: })
    secret, device = secret_in(answer), Device.waiting
    digests = [ device.code_digest, device.session_digest ]
    post settings_phones_authorization_path, params: { id: device.id, number: device.number }
    door("GET", "/", cookie: secret)

    assert_includes log.string, "/configuracoes/celular/autorizacao"
    kept = [ log.string, Event.all.to_json, Run.all.to_json, device.reload.to_json, refused.body, answer["location"], answer.body ].join
    { code:, secret:, digests: }.each { |what, values| Array(values).each { |value| assert_not kept.include?(value), "#{what}: #{kept.lines.find { it.include?(value) }}" } }
  ensure
    Rails.logger.stop_broadcasting_to(broadcast) if broadcast
  end

  test "with no way on, the computer's page makes no code" do
    in_person { Phone::Way.turn_off }
    get settings_phones_path
    assert_dom "button", text: "Autorizar um celular", count: 0

    post settings_phones_pairing_path
    assert_empty Device.all
  end

  private
    def new_code
      post settings_phones_pairing_path
      follow_redirect!
      css_select("#code").text.delete(" ")
    end
end
