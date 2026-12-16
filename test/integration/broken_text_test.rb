require "test_helper"

# assert_no_broken_text, the check every page test ends with, reads what the page shows and nothing else. Matched
# against the raw HTML it failed at random: a script's nonce is random base64 and spelled "NaN" now and then
# (issue #212).
class BrokenTextTest < ActionDispatch::IntegrationTest
  NONCE = "506K5fNANJ+NaN/undefined=="

  test "flags a missing translation anywhere in the markup, and an undefined or a NaN a reader sees" do
    [
      %(<p>NaN dias</p>),
      %(<p>Prazo: undefined</p>),
      %(<span class="translation_missing" title="translation missing: pt-BR.tasks.due">Due</span>),
      %(<div data-theme-light-label-value="Translation missing: pt-BR.theme.light"></div>),
      %(<button aria-label="undefined"></button>),
      %(<img src="/x.png" alt="NaN%">),
      %(<p>venceu há NaNd</p>),
      %(<p>R$ undefinedmil</p>),
      %(<div role="progressbar" aria-valuenow="NaN"></div>),
      %(<div role="meter" aria-valuetext="undefined de 3"></div>),
      %(<progress value="NaN" max="100"></progress>),
      %(<meter value="NaN"></meter>)
    ].each do |html|
      assert_raises(Minitest::Assertion, html) { assert_no_broken_text(html) }
    end
  end

  test "ignores the random values in the markup and words that only hold the letters" do
    assert_no_broken_text <<~HTML
      <meta name="csrf-token" content="Zx-undefined-NaN_q"><meta name="csp-nonce" content="#{NONCE}">
      <script nonce="#{NONCE}">let total = NaN</script><style>.undefined { color: red }</style>
      <p data-id="a+NaN/b">Finanças da padaria, nanicas e bananas, uma NAN de mentira e Undefined no título</p>
      <form><input type="hidden" name="authenticity_token" value="q-NaN-undefined-Zx"><input name="q" value="NaN"></form>
    HTML
  end

  test "passes every Configurações section whose nonce spells NaN and undefined" do
    get dev_session_path

    with_nonce(NONCE) do
      Nav::SETTINGS.each do |setting|
        get setting.path

        assert_select "script[nonce=?]", NONCE
        assert_match(/translation missing|undefined|NaN/i, response.body, "the raw HTML holds the nonce")
        assert_no_broken_text(response.body, setting.path)
      end
    end
  end

  private
    def with_nonce(nonce)
      config = Rails.application.env_config
      key = "action_dispatch.content_security_policy_nonce_generator"
      previous, config[key] = config[key], ->(_request) { nonce }
      yield
    ensure
      config[key] = previous
    end
end
