# What a gate shows, line by line, as the owner reads it (gates/_lines), from the page the last request answered.
module GateLines
  # A value of somebody else's as a line shows it, to where its quotation ends (Gate::Line).
  QUOTED = /“(?:\[[“”]\]|[^“”])*”/

  def gate_lines_shown
    Nokogiri::HTML(response.body).css("[data-gate-preview] li").map(&:text)
  end

  # A line with what somebody else wrote taken out: only Brain's words are left.
  def words_of_brain(line)
    line.gsub(QUOTED, "")
  end
end
