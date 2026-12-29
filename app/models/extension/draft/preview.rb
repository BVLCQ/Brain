# Where the preview stands for Criar com seu agente (P7-06f, ADR-0030 item 75), at a draft or at none: the demo there is, looked at once.
class Extension::Draft::Preview
  attr_reader :demo, :step

  def initialize(draft)
    @draft, @demo = draft, (Demo.current unless Demo.inside?)
    @stood, @step, @name = @demo&.state, @demo&.step, @demo&.previewed_name
  end

  # What Demo#state says of this draft's, or of one whose draft is gone from the disk, which is still his to enter and close; `another` while any
  # other demo is open; and `none`, also beside what another left when it died, since a new one opens over that.
  def standing
    @standing ||= if own? || gone? || (@draft && @stood == "closing") then @stood || "none"
    elsif @draft && @stood.in?(%w[ preparing ready ]) then "another"
    else "none"
    end
  end

  def own? = @draft.present? && @name == @draft.name
  def gone? = @draft.nil? && @name.present? && Extension::Draft.find(@name).nil?
  # The name of the draft it is of, which its own buttons go by.
  def name = gone? ? @name : @draft.name

  # Whether the files say something else since it opened, sound or not.
  def outdated? = own? && standing.in?(%w[ preparing ready ]) && demo.previewed_digest != @draft.reading.package&.digest

  def openable? = @draft.present? && standing.in?(%w[ none failed ended ]) && @draft.reading.ok? && Demo.available? && @draft.missing.none?
  def closable? = standing.in?(%w[ another preparing ready failed ended ])
  # Which of the demo's words the button that closes it has: one in this draft's way is closed, however far it got.
  def closing = standing == "another" ? "ready" : @stood

  # What the page watches: another demo in its place, ready as this one was, is another.
  def mark = [ @name, @stood, @step, @demo&.ends_at&.to_i ]
end
