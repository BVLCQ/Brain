# How a way stands now, in the words of the extension that gives it (N-02): what the `look` of its class answers, read strictly. The Core
# draws it on Configurações › Celular and asks it again before the way opens. An answer it cannot read, or none, is "não deu para saber",
# and never "pronto". It is asked as a page is drawn, so the extension looks in a few seconds at most, and writes nothing.
class Phone::Look
  # The two steps before his phones: the way's own, and the safe address.
  STEPS = %w[ way address ].freeze
  TEXT_MAX = 600
  TITLE_MAX = 80

  # A button that leads out: a page on the internet, in a tab of its own, or one of Brain's.
  Open = Data.define(:label, :url) do
    def outside? = url.start_with?("https:")
  end
  # What stops the way: at which step, the words, and what to press. `again` names the button that looks again ("Já instalei").
  Problem = Data.define(:step, :title, :text, :hint, :open, :again) do
    def initialize(title:, text:, step: "way", hint: nil, open: nil, again: nil) = super
  end
  # What he has to accept before the address is on: `what` is the very thing (a name that becomes public), and is asked again when it changes.
  Accept = Data.define(:title, :text, :what, :label)
  # What is worth knowing while it works.
  Notice = Data.define(:text, :open) do
    def initialize(text:, open: nil) = super
  end

  attr_reader :said, :problem, :accept, :notices

  class << self
    # How the way of the extension `name` stands. One that has no `look` has nothing to say, and nothing against it.
    def of(name)
      giver = Phone::Way.giver(name)
      return new(name) unless giver.respond_to?(:look)

      ActiveRecord::Base.while_preventing_writes { new(name, **Brain::Extensions.acting_as(name) { giver.look(port: Brain::PhonePort.number) }) }
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { phone_way: name })
      new(name, problem: { title: I18n.t("phones.look.unknown"), text: I18n.t("phones.look.unknown_text") })
    end

    # What the extension calls its step on the page ("… neste computador"), which is no state and is asked at any time; nil when it has none.
    def title_of(name)
      giver = Phone::Way.giver(name)
      giver.title.to_s.squish.first(TITLE_MAX).presence if giver.respond_to?(:title)
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { phone_way: name })
      nil
    end
  end

  def initialize(name, said: nil, problem: nil, accept: nil, notices: [])
    @name, @said = name, text(said)
    @problem = read(Problem, problem)
    @accept = read(Accept, accept)
    @notices = notices.map { read(Notice, it) }
    raise ArgumentError, "a problem is at one of #{STEPS.join(", ")}" if @problem && STEPS.exclude?(@problem.step)
  end

  # Whether nothing is left to accept: he accepts this very thing now, or did the last time the way opened.
  def accepted?(what = nil)
    accept.nil? || accept.what.in?([ what, Extension.find_by(name: @name)&.phone_way_accepted ].compact)
  end

  private
    def read(kind, said)
      kind.new(**said.to_h.to_h { |key, value| [ key, key == :open ? leads(value) : text(value) ] }) if said
    end

    def text(value)
      return if value.nil?
      raise ArgumentError, "words a person reads" unless value.is_a?(String) && value.present? && value.size <= TEXT_MAX

      value
    end

    def leads(said)
      return if said.nil?

      Open.new(**said).tap do |open|
        text(open.label)
        raise ArgumentError, "a button leads to https, or to a page of Brain's" unless open.url.to_s.match?(%r{\A(https://[a-z0-9][^\s@\\]*|/[a-z0-9][^\s\\]*)\z}i)
      end
    end
end
