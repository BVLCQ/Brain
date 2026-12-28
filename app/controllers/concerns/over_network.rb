# What the writes of an extension's network dialog share (P7-03b): which page it is over, and its words. A native extension's are
# its own (N-05): its code runs inside Brain and may connect by itself, so what is true of the rest is not said of it.
module OverNetwork
  extend ActiveSupport::Concern

  include RefusedOnPage, OverExtensions

  included { helper_method :network_words }

  private
    def network_words(key, **values) = t("configurations.extensions.networks.#{@extension.native? ? "native" : "package"}.#{key}", **values)

    def back_with(done, **values)
      redirect_to settings_extension_network_path(@extension.name), status: :see_other, notice: network_words(done, **values)
    end
end
