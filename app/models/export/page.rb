# An export as one HTML file that opens without Brain and without a network (J-03, spec/06 §4): Brain's own compiled
# stylesheet in both themes, a small script, and the data its search and filters read, all inside it.
#
# The three things it marks safe are never a text of the owner's or an agent's: the stylesheet and the script are
# Brain's own files, and the data is JSON with every `<`, `>` and `&` written as its escape, so no text in it can end its
# block. Every other text goes through Rails' escaping in exports/page.html.erb. The page's own policy refuses whatever
# is not these, by their digests: no request leaves it, and no other script runs in it.
class Export::Page
  STYLESHEET = Rails.root.join("app/assets/builds/tailwind.css")
  SCRIPT = Rails.root.join("app/javascript/exports/page.js")

  attr_reader :document

  def initialize(document, stylesheet: STYLESHEET)
    @document = document
    @stylesheet = Pathname(stylesheet)
  end

  # The refusal of a missing stylesheet comes before the view, which would wrap it in an error of its own.
  def to_html
    stylesheet
    ApplicationController.render(template: "exports/page", formats: :html, layout: false, locals: { page: self, document: })
  end

  # The build is made with the release, and by hand in a checkout: without it there is no page to write.
  def stylesheet
    @css ||= contents_of(@stylesheet).presence&.html_safe || raise(Brain::Error::Validation, I18n.t("exports.refusals.no_stylesheet"))
  end

  def script
    @js ||= contents_of(SCRIPT).html_safe
  end

  def data
    ERB::Util.json_escape(JSON.generate(document.data)).html_safe
  end

  def policy
    "default-src 'none'; style-src #{digest_of(stylesheet)}; script-src #{digest_of(script)}; img-src data:; base-uri 'none'; form-action 'none'"
  end

  private
    def contents_of(path)
      path.read(encoding: Encoding::UTF_8) if path.file?
    end

    def digest_of(text)
      "'sha256-#{Digest::SHA256.base64digest(text)}'"
    end
end
