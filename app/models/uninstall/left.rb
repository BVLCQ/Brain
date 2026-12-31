# One thing an uninstall could not take away: what it is, where, and why, in words for its last page and its note (P8-20).
class Uninstall::Left
  attr_reader :key, :values

  def initialize(key, **values)
    @key, @values = key, values
  end

  def to_s = I18n.t(key, scope: "uninstalls.left", **values)
end
