# What a phone's page has to press (ADR-0035 item 9; the owner's pick A of `celular`). Every button, link, form and lazy frame of Brain's
# pages, an extension's among them, is drawn by one of the four helpers below, so this is the one place that asks the door
# (Phone::Door.open_to) before it is drawn: what a phone would be refused is not there. A form says "no computador" in its place, and a
# link that was words in a sentence stays as words. On the computer nothing is asked.
module PhoneControlsHelper
  # What a link looks like when it is a control, and not words.
  CONTROLS = %w[ btn tab ].freeze

  def button_to(name = nil, options = nil, html_options = nil, &block)
    asked, html = block ? [ name, options ] : [ options, html_options ]
    super if within_reach?(asked, (html || {})[:method] || :post)
  end

  def link_to(name = nil, options = nil, html_options = nil, &block)
    asked, html = block ? [ name, options ] : [ options, html_options ]
    html ||= {}
    return super if within_reach?(asked, html.dig(:data, :turbo_method) || :get)

    unless html[:role].to_s == "tab" || CONTROLS.intersect?(token_list(html[:class]).split)
      tag.span(class: "inline-flex flex-wrap items-center gap-1") { safe_join([ block ? capture(&block) : name || url_for(asked), phone_badge ], " ") }
    end
  end

  def form_with(model: false, scope: nil, url: nil, format: nil, **options, &block)
    asked = url.nil? ? model : url
    verb = options[:method] || (model.try(:persisted?) ? :patch : :post)
    return super if asked == false || within_reach?(asked, verb)

    tag.p(phone_badge, data: { phone_refused: true })
  end

  def turbo_frame_tag(*ids, src: nil, target: nil, **attributes, &block)
    super if src.blank? || within_reach?(src, :get)
  end

  # Whether the page is asked for at the phone's door, by a phone that is in or by whoever else.
  def at_the_phone? = request.env.key?(PhonePortGuard::VISIT)

  # Whether whoever reads this page may ask for the address: always at the computer, and what the door lets by on a phone.
  def within_reach?(address, verb = :get)
    return true unless Current.from_a_phone?

    path = url_for(address).delete_prefix(request.base_url)[/\A[^?#]*/]
    return true unless path.start_with?("/")

    (@within_reach ||= {})[[ verb.to_s, path ]] ||= Phone::Door.open_to(verb.to_s.upcase, path).in?(%i[ anyone device ]) ? :yes : :no
    @within_reach[[ verb.to_s, path ]] == :yes
  end

  # The answers of a question that whoever reads it may give: one that lets an agent do more is given at the computer (ADR-0035 item 9).
  def answers_within_reach(question)
    Current.from_a_phone? ? question.options.reject { question.grant_for(it) } : question.options
  end

  private
    def phone_badge
      tag.span(t("phones.refused.badge"), class: "badge badge-ghost badge-sm")
    end
end
