# "Abrir a demo" (P-17): it answers, in a new tab, a page that takes that tab to the demo by itself. A redirect would not do: the
# page's own policy (`form-action 'self'`) stops a form whose answer leads to another port. The link has the demo's one-time
# code, so the page is kept nowhere and tells the demo nothing of where he came from.
class Setup::DemoEntriesController < Setup::BaseController
  include RefusedOnPage

  def create
    if (@link = Demo.current&.link(host: request.host))
      no_store
      response.headers["referrer-policy"] = "no-referrer"
      render layout: false, formats: :html
    else
      redirect_to setup_step_path("inicio"), status: :see_other, alert: t("setup.demo_entries.create.gone")
    end
  end
end
