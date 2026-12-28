# What the writes of an extension's network dialog share (P7-03b): which page it is over, and its words. A native extension's are
# its own (N-05): its code runs inside Brain and may connect by itself, so what is true of the rest is not said of it.
module OverNetwork
  extend ActiveSupport::Concern

  include RefusedOnPage, OverExtensions

  included { helper_method :network_words, :network_title, :network_back }

  private
    def network_words(key, **values) = t("configurations.extensions.networks.#{@extension.native? ? "native" : "package"}.#{key}", **values)

    # Its title is in its manifest, which may be there to read though its code or its package did not load.
    def network_title
      return Extension::Natives.title_of(@extension.name) if @extension.native?

      (@extension.manifest || Extension::LeftOut.all(Extension.where(id: @extension))[@extension.name])&.title.presence || @extension.name
    end

    def network_back = @extension.native? ? settings_developer_mode_path : settings_extensions_path

    # To the dialog, while it still has something to show.
    def back_with(done, **values)
      redirect_to @extension.network_state ? settings_extension_network_path(@extension.name) : network_back, status: :see_other, notice: network_words(done, **values)
    end
end
