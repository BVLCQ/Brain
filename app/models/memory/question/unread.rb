# A question whose words took longer to read than Regexp.timeout allows (#368): it names nothing Brain is sure of, so the records are not
# asked, and the banks are, with what he typed.
class Memory::Question::Unread < Memory::Question
  def record? = false
  def literal? = false

  private
    def classify = nil
end
