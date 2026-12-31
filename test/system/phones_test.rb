require "application_system_test_case"
require "support/phone_door"

# Configurações › Celular in a browser (P8-16): the keys, the page that goes on by itself when the phone answers, with the live connection
# down too, and what a refresh leaves alone.
class PhonesSystemTest < ApplicationSystemTestCase
  include DiskFixtures, PhoneDoor

  ACCEPT = { title: "O nome deste computador vira público", text: "Vai só o nome.", what: "padaria-demo", label: "Tudo bem, este nome pode ser público" }.freeze

  setup do
    reduce_motion
    visit dev_session_path
  end

  test "goes from nothing to a phone that is in with the keyboard alone" do
    Batches::PhoneWay.says = { said: "ligada, com a sua conta", accept: ACCEPT }
    visit settings_phones_path
    assert_selector "[data-phones-step=address]"
    press "l"
    assert page.evaluate_script("document.activeElement.name === 'accepted'"), "not before he accepts the name"
    assert_nil Phone::Way.open
    visit settings_phones_path
    press "t"
    assert_checked_field "accepted"
    until_answered { press "l" }
    assert_selector "[data-phones-step=phone]"
    until_answered { press "n" }
    assert_selector "[data-phones-qr] svg"
    assert_no_axe_violations

    offer
    assert_selector "[data-phones-compare] #number", text: Device.waiting.number
    assert_no_axe_violations
    until_answered { press "s" }
    assert_selector "[data-phones-switch=on]"
    assert_selector "[data-phone=in]", text: "iPhone"

    press "r"
    assert_selector "[data-phones-question]"
    assert_no_axe_violations
    press :escape
    assert_no_selector "[data-phones-question]"
    assert_current_path settings_phones_path
    press "z"
    assert_selector "#tirar-todos"
    until_answered { press "s" }
    assert_selector "[data-phones-step=phone]"
    assert_empty Device.listed
  end

  test "goes on by itself with the live connection down, when the phone answers and when the way goes off" do
    open_way
    visit settings_phones_path
    until_answered { press "n" }
    page.execute_script("document.querySelectorAll('turbo-cable-stream-source').forEach(it => it.remove())")
    offer
    assert_selector "[data-phones-compare]"

    fill_in "Nome deste aparelho", with: "Celular da bancada"
    in_person { Phone::Way.turn_off }
    assert_no_selector "[data-phones-compare]"
  end

  test "a refresh while he compares keeps the name typed and the focus" do
    open_way
    pair
    visit settings_phones_path
    field = find_field("Nome deste aparelho")
    field.fill_in with: "Celular da bancada"
    until_refreshed { in_person { Task.find_by!(code: "TASK-0902").park } }
    assert_field "Nome deste aparelho", with: "Celular da bancada"
    assert page.evaluate_script("document.activeElement.name === 'name'")
    until_answered { click_on "É este, autorizar" }
    assert_selector "[data-phone=in]", text: "Celular da bancada"
  end

  test "two windows show the same code, and the older one goes to the newer's" do
    open_way
    visit settings_phones_path
    until_answered { press "n" }
    first = find("#code").text
    in_person { Device.start_pairing }
    assert_no_selector "#code", text: first
    assert_selector "#code", text: Device.waiting.pairing_code.scan(/.{4}/).join(" ")
  end

  test "the seconds go down, and a code that ends is said without a press" do
    open_way
    visit settings_phones_path
    until_answered { press "n" }
    assert_selector "[role=timer]", text: /\A1:5\d\z/
    Device.sole.update_columns(code_ends_at: 1.second.ago)
    assert_selector "#ended", text: "os dois minutos passaram"
    until_answered { press "n" }
    assert_selector "#code"
    until_answered { press :escape }
    assert_no_selector "#code"
    assert_empty Device.all
  end

  test "the QR is read by the browser's own picture in the dark theme: dark on light, with its edge" do
    open_way
    pair_code = in_person { Device.start_pairing }
    emulate_color_scheme(:dark)
    visit settings_phones_path
    shown = page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector("[data-phones-qr]"), svg = box.querySelector("svg"), light = (color) => { const c = new OffscreenCanvas(1, 1).getContext("2d"); c.fillStyle = color; c.fillRect(0, 0, 1, 1); const [ r, g, b ] = c.getImageData(0, 0, 1, 1).data; return (r + g + b) / 3 }
        return [ light(getComputedStyle(box).backgroundColor), light(getComputedStyle(svg).fill), light(getComputedStyle(document.body).backgroundColor), svg.getBoundingClientRect().width ]
      })()
    JS
    assert_operator shown[0], :>, 240
    assert_operator shown[1], :<, 80
    assert_operator shown[2], :<, 100, "the page itself is dark"
    assert_operator shown[3], :>, 180
    assert_no_axe_violations
    assert pair_code
  end

  test "the name changes in its row with ⌘↵, and Esc leaves it" do
    open_way
    authorized
    visit settings_phones_path
    press "e"
    assert_field "Nome deste aparelho", with: "iPhone"
    fill_in "Nome deste aparelho", with: "Celular da bancada"
    until_answered { find_field("Nome deste aparelho").send_keys([ :control, :enter ]) }
    assert_selector "[data-phone=in]", text: "Celular da bancada"
    assert_no_selector "[data-phones-rename]"
  end

  private
    def press(key) = page.driver.browser.action.send_keys(key).perform

    # The phone, on its own side of the door.
    def offer = door("POST", "/celular", params: { code: Device.waiting.pairing_code })
end

class PhonesMobileSystemTest < MobileSystemTestCase
  include DiskFixtures, PhoneDoor

  setup do
    reduce_motion
    visit dev_session_path
  end

  test "fits a narrow screen in each state, with long names and a long address" do
    Batches::PhoneWay.address = "https://#{"padaria-demo-da-esquina-de-baixo" * 1}.rede-de-nome-comprido-demo.example:8444"
    Batches::PhoneWay.says = { problem: { title: "Entre na sua conta", text: "Ninguém entrou nela.", open: { label: "Abrir o site", url: "https://praca-demo.example/" }, again: "Já entrei" } }
    assert_fits "[data-phones-problem]"
    Batches::PhoneWay.says = { accept: PhonesSystemTest::ACCEPT.merge(what: "padaria-demo" * 5) }
    assert_fits "[data-phones-accept]"
    Batches::PhoneWay.says = nil
    open_way
    assert_fits "[data-phones-step=phone]"
    in_person { Device.start_pairing }
    assert_fits "[data-phones-qr]"
    Device.offer(Device.waiting.pairing_code, user_agent: PhoneDoor::IPHONE)
    assert_fits "[data-phones-compare]"
    let_in(Device.waiting, name: "x" * 80)
    assert_fits "[data-phone=in]"
    [ { tirar: Device.last.id }, { tirar: "todos" }, { renomear: Device.last.id } ].each { assert_fits "[data-phones-question], [data-phones-rename]", **it }
    in_person { Phone::Way.turn_off }
    assert_fits "[data-phones-switch=off]"
  end

  private
    def assert_fits(selector, **params)
      visit settings_phones_path(params)
      assert_selector selector
      assert_operator page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, selector
      over = page.evaluate_script("[...document.querySelectorAll('main .card, main .card p, main .card li, main .card button')].filter(it => it.checkVisibility() && (it.getBoundingClientRect().right > innerWidth || it.scrollWidth > it.clientWidth + 1)).map(it => it.outerHTML.slice(0, 160))")
      assert_empty over, selector
      assert_no_axe_violations
    end
end
