# The preview of a draft (P7-06f, ADR-0030 item 75): the demo of P-17 with the draft turned on in it, in a process of its own. His acts, in person: each starts
# or ends a program on his computer (Demo). It is entered as the demo is (Setup::DemoEntriesController).
class Configurations::ExtensionDrafts::PreviewsController < Configurations::ExtensionDrafts::BaseController
  def create
    draft.preview(shown: params[:shown])
    redirect_to draft_page, status: :see_other
  end

  # Whatever demo is open is what stands in this one's way, so it closes that one, whether or not its draft is still there.
  def destroy
    Demo.current&.close
    redirect_to draft_page, status: :see_other
  end
end
