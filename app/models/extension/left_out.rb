# The packages that are not running, by the name their card has, each with why (spec/11 §7): those this start left out, one
# that took the name of a native extension whose row is still there, and each declarative extension of `rows` whose package
# is not there. Extensões shows them off and Saúde tells them.
module Extension::LeftOut
  extend self

  def all(rows)
    registry.broken.merge(over_natives, gone(rows))
  end

  private
    def registry = Brain::Extensions.registry

    def over_natives
      names = registry.packages.any? ? Extension.native.where(name: registry.packages.keys).pluck(:name) : []
      names.to_h { |name| [ name, left(name, registry.manifest(name).title, I18n.t("extensions.refusals.package_name_taken", name:)) ] }
    end

    # When nothing of the folder was read, that is the reason, and not that this one's package went away.
    def gone(rows)
      why = registry.broken[Brain::Extensions::Declarative::Loader::FOLDER_NAME]&.message || I18n.t("extensions.errors.package_missing")
      (rows.where(kind: "declarative").pluck(:name) - registry.packages.keys - registry.broken.keys).to_h { [ it, left(it, it, why) ] }
    end

    def left(name, title, message) = Brain::Extensions::Declarative::Loader::Left.new(name:, title:, message:)
end
