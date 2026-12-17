# Atalhos (O-09): every page's number key. Brain gives each a default (lib/nav.rb), and the owner gives any page, the
# Core's included, a key of his own, takes its key away, or gives it back to Brain's default. A key he set is kept in
# Preference#number_keys and never moves when extensions come and go. A number another page held goes to the page he
# gives it to, and the toast says which page lost it.
class Configurations::NumberKeysController < Configurations::BaseController
  include RefusedOnPage

  command "settings.number_key_set", on: :update, kind: :owner_act, scope: :number_key, ui: true, inverse: "events.undo",
    params: { number: { type: :string, enum: Nav::KEY_ORDER } }, example: { number: "8" }
  command "settings.number_key_reset", on: :destroy, kind: :owner_act, ui: true, inverse: "events.undo", example: {}

  def index
    @owner_keys = Preference.current.number_keys
    @entries = Nav.entries(owner_keys: @owner_keys)
    @kept = kept_keys
  end

  # A number, or none (`number` left out) to take the page's key away.
  def update
    change { |preference| preference.set_number_key(params[:page], params.dig(:number_key, :number)) }
  end

  def destroy
    change { |preference| preference.reset_number_key(params[:page]) }
  end

  private
    # The keys the owner set for pages the nav does not list now, an extension's that is off: each kept with its page's
    # name, from the extension's registry, so it never moves (O-09).
    def kept_keys
      listed = @entries.map(&:key)
      labels = Brain::Extensions.registry.entries(:nav_item).to_h { [ it.key, it.attributes[:label] ] }

      @owner_keys.filter_map do |page, number|
        [ number, labels[page] ? t(labels[page]) : t("configurations.number_keys.index.other_page") ] if number && listed.exclude?(page)
      end.to_h
    end

    def change
      preference = Preference.current
      before = Nav.entries(owner_keys: preference.number_keys)
      yield preference
      @entries = Nav.entries(owner_keys: preference.number_keys)
      @owner_keys = preference.number_keys
      summary = summary_of(before, @entries)

      respond_to do |format|
        format.html { redirect_to settings_number_keys_path, status: :see_other, notice: summary }
        format.json { render :changed, layout: "command", locals: { summary: } }
      end
    end

    # What changed, in the owner's words: the page's key now, and each other page that lost its key to it.
    def summary_of(before, after)
      page = after.find { it.key == params[:page] }
      lost = after.select { |entry| entry != page && entry.number.nil? && before.find { it.key == entry.key }&.number }
      name = page ? t(page.label) : params[:page]
      line = if action_name == "destroy"
        page&.number ? t("configurations.number_keys.summaries.reset", page: name, number: page.number) : t("configurations.number_keys.summaries.reset_none", page: name)
      else
        page&.number ? t("configurations.number_keys.summaries.set", page: name, number: page.number) : t("configurations.number_keys.summaries.cleared", page: name)
      end

      lost.any? ? "#{line} #{t("configurations.number_keys.summaries.lost", pages: lost.map { t(it.label) }.to_sentence)}" : line
    end
end
