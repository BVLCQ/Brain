# An extension's own template inside a page of the Core's (spec/11 §3): the one way the Core draws one. It is drawn in the extension's voice,
# with every write refused (Brain::Extensions.drawing). Where its class was refused (ExtensionAnswers), or the template is, one sentence takes
# its place and the rest of the page stands. A package's page is the Core's own template, and is drawn as one.
module ExtensionPartsHelper
  def extension_part(extension, template, **locals)
    return render(template:, locals:) if Brain::Extensions.registry.package(extension)
    return extension_unanswered(extension) if @unanswered == extension

    Brain::Extensions.drawing(extension) { render(template:, locals:) }
  rescue ActionView::Template::Error => error
    raise unless [ ActiveRecord::ReadOnlyError, *ExtensionAnswers::REFUSALS ].any? { error.cause.is_a?(it) }

    Rails.error.report(error.cause, handled: true, context: { extension:, template: })
    extension_unanswered(extension)
  end

  def unanswered_line(extension) = t("extension_pages.unanswered", title: Brain::Extensions.registry.shown_title(extension))

  private
    def extension_unanswered(extension)
      tag.p(unanswered_line(extension), role: "status", class: "alert alert-soft alert-warning text-sm", data: { extension_unanswered: extension })
    end
end
