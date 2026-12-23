module GatesHelper
  # A gate's line (Gate::Line) on a page: Brain's words, and each value somebody else wrote set apart from them, in a box
  # of its own and in its own direction, so a right-to-left text never turns the words around it.
  def gate_line(line)
    safe_join(line.shown.map { it.is_a?(Gate::Line::Shown) ? tag.bdi(it, class: "b-theirs") : it })
  end
end
