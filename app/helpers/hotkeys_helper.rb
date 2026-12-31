# A key presses a visible control (keyboard.md §1, E-02). These helpers write the control's hotkey binding and its
# aria-keyshortcuts together, so a key is declared once and the cheat sheet, the keycaps and the tests read it back
# from the control.
#
#   hotkey_link_to t(".tasks"), "/tarefas", key: "2"
#   hotkey_button_to t(".close"), task_closure_path(@task), key: "d", class: "btn btn-sm"
#   tag.button t(".jump"), **hotkey_options("mod+k", data: { action: "jump#open" })
module HotkeysHelper
  # Keys beyond one letter or digit: the Stimulus key filters that press the control (the names `question`,
  # `slash` and `backtick` are mapped in controllers/application.js) and the aria-keyshortcuts value. `mod+k` is ⌘K on a Mac and
  # Ctrl+K elsewhere (E-04), `mod+z` ⌘Z and Ctrl+Z (Desfazer, E-11), and `mod+enter` ⌘↵ and Ctrl+↵ (save or submit); both are bound, and the cheat sheet shows
  # the one of the owner's system. `[` and `]` move the board's selected card a column left or right (Tarefas, P3-07).
  KEYS = {
    "mod+k" => [ %w[ meta+k ctrl+k ], "Meta+K Control+K" ],
    "?" => [ %w[ shift+question question ], "?" ],
    "`" => [ %w[ backtick ], "`" ],
    "/" => [ %w[ slash shift+slash ], "/" ],
    "mod+z" => [ %w[ meta+z ctrl+z ], "Meta+Z Control+Z" ],
    "mod+enter" => [ %w[ meta+enter ctrl+enter ], "Meta+Enter Control+Enter" ],
    "esc" => [ %w[ esc ], "Escape" ],
    "[" => [ %w[ bracketleft ], "[" ],
    "]" => [ %w[ bracketright ], "]" ]
  }.freeze

  SINGLE_KEY = /\A[a-z0-9]\z/

  # link_to's arguments, plus the key. The HTML options come as a hash or as keywords (`class: "btn"`), as in link_to.
  def hotkey_link_to(name = nil, options = nil, html_options = nil, key:, **attributes, &block)
    if block
      link_to name, hotkey_options(key, **(options || {}), **attributes), &block
    else
      link_to name, options, hotkey_options(key, **(html_options || {}), **attributes)
    end
  end

  def hotkey_button_to(name = nil, options = nil, html_options = nil, key:, **attributes, &block)
    if block
      button_to name, hotkey_options(key, **(options || {}), **attributes), &block
    else
      button_to name, options, hotkey_options(key, **(html_options || {}), **attributes)
    end
  end

  # The control's options with the key merged into its own data-controller, data-action and aria. A control with no
  # key (a nav entry the owner left without a number, O-09) keeps its options as they are, and so does one whose key is off.
  # What the key does with the control is a press; a box to write in takes the focus (`does: :focus`).
  def hotkey_options(key, data: {}, aria: {}, does: :click, **options)
    return options.merge(data:, aria:) unless key && key_acts?(key)

    @escape_taken = true if key == "esc"
    filters, shortcuts = hotkey_binding(key)
    keydowns = filters.map { "keydown.#{it}@document->hotkey##{does}" }

    options.merge(
      data: data.merge(controller: token_list(data[:controller], "hotkey"), action: [ *keydowns, data[:action] ].compact.join(" ")),
      aria: aria.merge(keyshortcuts: shortcuts))
  end

  # Whether a control of the page itself has Esc (Celular's Cancelar). The layout, drawn after the page, asks it for the "<" of
  # Configurações' menu, which leaves the key to that one: a key has one control on a page (keyboard.md §4).
  def escape_taken? = @escape_taken.present?

  # The key of a control that one of many rows carries (a board's card): the binding rides in data attributes, and the
  # card_keys controller puts it on the selected row's control only, so a key still has one control per page. The same for
  # a control of a part that is not always in sight.
  def row_hotkey_data(key)
    return {} unless key_acts?(key)

    filters, shortcuts = hotkey_binding(key)
    { row_key: shortcuts, row_key_action: filters.map { "keydown.#{it}@document->hotkey#click" }.join(" ") }
  end

  # Whether a key does anything: one of a single character does nothing while the owner has them off on Atalhos (WCAG 2.1.4).
  def key_acts?(key)
    key.to_s.length > 1 || letter_keys?
  end

  # The page's <body> says when they are off: the browser's guard (keyboard_helpers.js) and the caps read it there, so a dialog
  # that stays open through a refresh obeys it too.
  def letter_keys_mark
    tag.attributes(data: { letter_keys: ("off" unless letter_keys?) })
  end

  # Read once for each answer: a frame's has no shell.
  def letter_keys?
    return @letter_keys if defined?(@letter_keys)

    @letter_keys = (@shell || Preference.current).letter_keys?
  end

  # How the owner reads a key outside the keycaps (the sidebar's Ir para…): ⌘K on a Mac, Ctrl+K elsewhere.
  def hotkey_label(key)
    if key == "mod+k"
      mac? ? "⌘K" : "Ctrl+K"
    else
      hotkey_binding(key).last
    end
  end

  private
    def hotkey_binding(key)
      KEYS.fetch(key) do
        if key.to_s.match?(SINGLE_KEY)
          [ [ key.to_s ], key.to_s ]
        else
          raise ArgumentError, "no hotkey binding for #{key.inspect}"
        end
      end
    end

    def mac?
      request.user_agent.to_s.match?(/Macintosh|Mac OS X/)
    end
end
