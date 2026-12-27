# What the server says of a field, changed in the page a refresh brings and nowhere else: the morph gets it as it would get a record that
# changed, in shapes no page of Brain's has today (a list with none marked, a first option that is disabled, one that left).
module ServedFields
  # `js` is given the fresh field, as `it`, and `args`.
  def refresh_with(css, js, *args)
    execute_script(<<~JS, css, args)
      const [ css, args ] = arguments
      addEventListener("turbo:before-render", ({ detail }) => ((it) => { #{js} })(detail.newBody.querySelector(css)), { once: true })
    JS
    until_refreshed { Current.set(presence: "agent", actor_name: "claude-code") { Question.ask(text: "A farinha do dia #{Question.count} chegou?", prov: "observado", source: "SRC-0007") } }
  end

  LIST = <<~JS
    const [ options, marked, multiple ] = args
    it.multiple = multiple
    it.replaceChildren(...options.map((value) => {
      const option = new Option(value.replace("-", ""), value.replace("-", ""), marked.includes(value), marked.includes(value))
      option.disabled = value.startsWith("-")
      return option
    }))
  JS

  # Each step is the options the server offers and the ones it marks; a name with a hyphen before it is disabled.
  def refresh_list(css, options, marked, multiple: false) = refresh_with(css, LIST, options.scan(/-?./), marked.chars, multiple)

  def shown_in(css) = evaluate_script("[ ...document.querySelector(arguments[0]).selectedOptions ].map((it) => it.value).join('')", css)

  def choose_in(css, values)
    execute_script("for (const it of document.querySelector(arguments[0]).options) it.selected = arguments[1].includes(it.value)", css, values)
  end

  # What he left alone is always what the server says, however many times it changes, and what he chose is his through every one of them.
  def assert_a_list_is_his_or_the_servers(css)
    { "earlier, then later" => [ %w[ abcd d ], %w[ abcd c c ], %w[ abcd a a ], %w[ abcd b b ], %w[ abcd d d ] ],
      "none marked" => [ %w[ abc b ], [ "abc", "", "a" ], %w[ abc c c ], [ "abc", "", "a" ], %w[ abc b b ] ],
      "the first disabled" => [ %w[ -abc c ], [ "-abc", "", "b" ], %w[ -abc c c ], [ "-abc", "", "b" ] ],
      # The morph marks what shows, so a list has none marked only until its first refresh.
      "none marked as it was drawn" => [ [ "abc", "" ], %w[ abc c c ], %w[ abc a a ] ],
      "none marked as it was drawn, the first disabled" => [ [ "-abc", "" ], %w[ -abc c c ], %w[ -abc b b ] ],
      "an option that leaves" => [ %w[ abc c ], %w[ ab b b ], %w[ b b b ], %w[ abc a a ], %w[ abc c c ] ] }.each do |name, (first, *steps)|
      follow_a_list css, name, first, steps
    end
    follow_a_list css, "several", %w[ abc ac ], [ %w[ abc b b ], %w[ abc ab ab ], [ "abc", "", "" ], %w[ abc c c ] ], multiple: true

    { "his, every way" => [ %w[ abcd c ], "b", %w[ abcd a b ], %w[ abcd d b ], %w[ abcd b b ], %w[ abcd c b ], %w[ abcd a b ] ],
      "his, with none marked" => [ [ "abc", "" ], "c", %w[ abc b c ], [ "abc", "", "c" ], %w[ abc a c ] ],
      "his, the first disabled" => [ [ "-abc", "" ], "c", %w[ -abc b c ], [ "-abc", "", "c" ] ],
      "his, and the marked one leaves" => [ %w[ abc a ], "b", %w[ bc c b ], %w[ bc b b ], %w[ abc c b ], %w[ abc a b ] ],
      "his, among others that come" => [ %w[ bc c ], "b", %w[ abcd d b ], %w[ abcd a b ] ],
      "his leaves, and the list is the server's again" => [ %w[ abc a ], "b", %w[ ac c c ], %w[ abc a a ], %w[ abc b b ] ] }.each do |name, (first, chosen, *steps)|
      follow_a_list css, name, first, steps, chosen:
    end
    follow_a_list css, "several of his", %w[ abc a ], [ %w[ abc ab bc ], %w[ ac a c ], %w[ abc a c ] ], chosen: "bc", multiple: true
    follow_a_list css, "none, by his hand", %w[ abc a ], [ %w[ abc b ] + [ "" ], %w[ abc a ] + [ "" ] ], chosen: "", multiple: true
  end

  # Two forms with a group of the same name, at the top of the page: each option is its value, and `ids` says whether the morph can
  # pair them by more than their place.
  GROUPS = <<~JS
    const [ options, marked, ids ] = args
    const box = document.createElement("div")
    box.id = "served-groups"
    box.innerHTML = [ "one", "two" ].map((form) => `<form id="${form}">${options.map((value) =>
      `<input type="radio" name="tipo" value="${value}" ${ids ? `id="${form}-${value}"` : ""} ${marked.includes(value) ? "checked" : ""}>`).join("")}</form>`).join("")
    it.querySelector("#served-groups")?.remove()
    it.prepend(box)
  JS

  # A group is one field, of one form: he picks in the first, and the second, which he left alone, always has what the server says.
  def assert_a_group_is_his_or_the_servers
    { "left alone" => [ %w[ abcd d ], nil, %w[ abcd c c ], %w[ abcd a a ], %w[ abcd b b ], %w[ abcd d d ], [ "abcd", "", "" ], %w[ abcd c c ] ],
      "none marked, left alone" => [ [ "abc", "" ], nil, %w[ abc c c ], %w[ abc a a ] ],
      "his" => [ %w[ abcd c ], "b", %w[ abcd a b ], %w[ abcd d b ], %w[ abcd b b ], %w[ abcd c b ], %w[ abcd a b ] ],
      "his, with none marked" => [ [ "abc", "" ], "c", %w[ abc b c ], %w[ abc c c ], %w[ abc a c ] ],
      "his, and the marked one leaves" => [ %w[ abc a ], "b", %w[ bc c b ], %w[ bc b b ], %w[ abc c b ], %w[ abc a b ] ],
      "his leaves" => [ %w[ abc a ], "b", %w[ ac c c ], %w[ abc a a ], %w[ abc b b ] ] }.each do |name, (first, chosen, *steps)|
      [ true, false ].each do |ids|
        execute_script("const args = arguments[0]; ((it) => { #{GROUPS} })(document.querySelector('main'))", [ first[0].chars, first[1], ids ])
        execute_script("document.querySelector(`#one [value=${arguments[0]}]`).checked = true", chosen) if chosen
        steps.each_with_index do |(options, marked, expected), index|
          refresh_with "main", GROUPS, options.chars, marked, ids
          assert_equal [ expected, marked ], %w[ one two ].map { |form| evaluate_script("document.querySelector(`#${arguments[0]} :checked`)?.value ?? ''", form) }, "#{name}, step #{index + 1}, #{ids ? "with" : "without"} ids"
        end
      end
    end
  end

  private
    def follow_a_list(css, name, first, steps, chosen: nil, multiple: false)
      # Nobody chose anything yet: the list as the server first drew it.
      execute_script("const args = arguments[1]; ((it) => { #{LIST} })(document.querySelector(arguments[0]))", css, [ first[0].scan(/-?./), first[1].chars, multiple ])
      choose_in css, chosen if chosen
      steps.each_with_index do |(options, marked, expected), index|
        refresh_list css, options, marked, multiple: multiple
        assert_equal expected, shown_in(css), "#{name}, step #{index + 1}"
      end
    end
end
