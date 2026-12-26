module GatesHelper
  # The key of "mostrar tudo", on the first one of the page or of the dialog; the others are a Tab away. In the
  # setup `v` is Voltar, so there all of them are.
  WHOLE_KEY = "v"

  # A gate's line (Gate::Line) on a page: Brain's words, and each value somebody else wrote set apart from them, in a box
  # of its own and in its own direction, so a right-to-left text never turns the words around it.
  def gate_line(line)
    safe_join(line.shown.map { it.is_a?(Gate::Line::Shown) ? tag.bdi(spaced(it), class: "b-theirs") : it })
  end

  # What somebody else wrote, beside a control that acts at once: marked as a gate's line marks it.
  def theirs(text) = gate_line(Gate::Line.theirs(text))

  # Under a line whose values were cut: each of them whole, in a box of its own, before he decides.
  def gate_whole(line)
    whole_text(t("gates.line.whole"), line.whole) if line.whole.any?
  end

  # Texts of somebody else's to be read whole, behind the control `label` names; a block's words come before them.
  def whole_text(label, texts, &note)
    key = (WHOLE_KEY unless @whole_key_given || @step.is_a?(Setup::Step))
    @whole_key_given = true
    tag.details class: "text-xs", data: { whole: true } do
      safe_join [ tag.summary(label, **hotkey_options(key, class: "link w-fit cursor-pointer")), (capture(&note) if note), *texts.map { theirs_box(it) } ]
    end
  end

  # A long text of somebody else's as it was written, line by line: only what nobody sees is written out. It is as tall as
  # its text: a box that scrolled would hide its end, which is what he opens it for.
  def theirs_box(text)
    tag.ul class: "b-theirs-box" do
      safe_join(Gate::Line.payload(text).map { tag.li(gate_line(it), class: "b-line min-h-5 whitespace-pre-wrap") })
    end
  end

  private
    # The value with room around each line break's ↵, which would else be read as part of the words beside it.
    def spaced(shown)
      safe_join(shown.split(/((?<!\[)↵)/).map { it == "↵" ? tag.span(it, class: "mx-1 text-muted") : it })
    end
end
