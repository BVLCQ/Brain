# How a way stands now, in the words of the extension that gives it (N-02): what the `look` of its class answers, read strictly. The Core
# draws it on Configurações › Celular and asks it again before the way opens. An answer it cannot read, or none, is "não deu para saber",
# and never "pronto". It is asked as a page is drawn, so the extension looks in less than Asked::LIMIT, and writes nothing.
class Phone::Look
  # The two steps before his phones: the way's own, and the safe address.
  STEPS = %w[ way address ].freeze
  TEXT_MAX = 600
  TITLE_MAX = 80

  # A button that leads out: a page on the internet, in a tab of its own, or one of Brain's; or, with `program`, the owner's own program that
  # the way needs, which the extension opens on this computer (Phone::Way.open_program).
  Open = Data.define(:label, :url, :program) do
    def initialize(label:, url: nil, program: false) = super(label:, url:, program: program == true)
    def outside? = url.to_s.start_with?("https:")
  end
  # What stops the way: at which step, the words, and what to press. `again` names the button that looks again ("Já instalei"). One that
  # `closes` also closes the door of a way that is on (Phone::Way.watch).
  Problem = Data.define(:step, :title, :text, :hint, :open, :again, :closes) do
    def initialize(title:, text:, step: "way", hint: nil, open: nil, again: nil, closes: false) = super(closes: closes == true, title:, text:, step:, hint:, open:, again:)
  end
  # What he has to accept before the address is on: `what` is the very thing (a name that becomes public), and is asked again when it changes.
  Accept = Data.define(:title, :text, :what, :label)
  # What is worth knowing while it works.
  Notice = Data.define(:text, :open) do
    def initialize(text:, open: nil) = super
  end

  attr_reader :said, :problem, :accept, :notices

  class << self
    # How the way of the extension `name` stands, for a page: what it answered in the last few seconds, or now. One that has no `look` has
    # nothing to say, and nothing against it.
    def of(name) = Asked.shared([ name, :look ]) { read(name) } || unknown(name)

    # The same for the press that opens the door, which is never told what a page was.
    def now(name) = Asked.afresh([ name, :look ]) { read(name) } || unknown(name)

    # What its `turn_on` found to stop it (Brain::Extensions::PhoneWayRefused), read as strictly as a `look`'s problem, and in the extension's
    # voice too: the error is an object of its own.
    def refused(name, refusal)
      Phone::Way.reading(name) do
        problem = refusal.problem
        raise ArgumentError, "a way is refused for a problem, not #{problem.class}" unless problem.is_a?(Hash)

        new(name, problem:)
      end || unknown(name)
    rescue *Phone::Way::FAILURES => error
      Rails.error.report(error, handled: true, context: { phone_way: name })
      unknown(name)
    end

    # What the extension calls its step on the page ("… neste computador"), which is no state; nil when it has none.
    def title_of(name)
      Asked.shared([ name, :title ]) { Phone::Way.reading(name) { it.title.to_s.squish.first(TITLE_MAX).presence if it.respond_to?(:title) } }
    end

    # What the program that brings the phone here is called on the phone, for the page of a computer that does not answer. Only one that ships
    # with Brain is named there: that page has no room to say whose the words are.
    def program_of(name)
      return unless Extension.find_by(name:)&.kind == "official"

      Asked.shared([ name, :program ]) { Phone::Way.reading(name) { it.phone_program.to_s.squish.first(TITLE_MAX).presence if it.respond_to?(:phone_program) } }
    end

    private
      def read(name)
        said = Phone::Way.reading(name) { it.respond_to?(:look) ? it.look(port: Brain::PhonePort.number) : {} }
        raise ArgumentError, "a way answers a Hash of how it stands, not #{said.class}" unless said.is_a?(Hash)

        new(name, **said)
      end

      def unknown(name) = new(name, problem: { title: I18n.t("phones.look.unknown"), text: I18n.t("phones.look.unknown_text") })
  end

  def initialize(name, said: nil, problem: nil, accept: nil, notices: [])
    @name, @said = name, text(said)
    @problem = read(Problem, problem, :title, :text)
    @accept = read(Accept, accept, *Accept.members)
    @notices = notices.map { read(Notice, it, :text) }
    raise ArgumentError, "a problem is at one of #{STEPS.join(", ")}" if @problem && STEPS.exclude?(@problem.step)
  end

  # Whether nothing is left to accept: he accepts this very thing now, or did the last time the way opened.
  def accepted?(what = nil)
    accept.nil? || accept.what.in?([ what, Extension.find_by(name: @name)&.phone_way_accepted ].compact)
  end

  private
    # `needed` are those it cannot go without: said, and not nil.
    def read(kind, said, *needed)
      return if said.nil?

      kind.new(**said.to_h { |key, value| [ key, plain(key, value) ] }).tap do |read|
        raise ArgumentError, "#{kind.name.demodulize} says #{needed.to_sentence}" if needed.any? { read.public_send(it).nil? }
      end
    end

    def plain(key, value)
      case key
      when :open then leads(value)
      when :closes then value == true
      else text(value)
      end
    end

    def text(value)
      return if value.nil?
      raise ArgumentError, "words a person reads" unless value.is_a?(String) && value.present? && value.size <= TEXT_MAX

      # A plain one: a kind of String of the extension's own would run its code as the page is drawn, or go out as markup.
      String.new(value)
    end

    def leads(said)
      return if said.nil?

      open = Open.new(**said)
      open.with(label: text(open.label), url: open.url && String.new(open.url)).tap do |open|
        raise ArgumentError, "a button has words" unless open.label
        raise ArgumentError, "a button leads to https, or to a page of Brain's" unless open.program ? open.url.nil? : open.url.to_s.match?(%r{\A(https://[a-z0-9][^\s@\\]*|/[a-z0-9][^\s\\]*)\z}i)
      end
    end
end
