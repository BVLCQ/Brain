# Criar com seu agente (P7-06d, P7-06f), and the dialogs and refusals over it: the drafts his agent wrote, the one he is at (`rascunho`, by its
# name), what its files say now, and the preview that is open, if one is.
module OverDrafts
  extend ActiveSupport::Concern

  included { helper_method :draft_name, :draft_page }

  private
    # The name the page's address has, or that a dialog of the page's gives back.
    def draft_name = params[:rascunho].to_s.then { it if Brain::Extensions::Declarative.name?(it) }
    def draft_page = settings_extension_request_path(rascunho: draft_name)

    # What the page watches is taken before it reads, so what changes meanwhile is seen by its next look.
    def set_drafts
      Extension::Draft.bring_back_left
      @signature = drafts_signature
      @request = t("configurations.extension_requests.show.request")
      @drafts, @left_out, @closed, @draft = drafts_listed.drafts, drafts_listed.left_out, drafts_listed.closed, draft_here
      @reading, @standing = @draft&.reading, @draft&.standing
      @preview = preview_here
    end

    # Which drafts there are, what the disk says of each one's files, and where the preview stands; the one he is at is looked at by itself, as its
    # deletion will be.
    def drafts_signature
      Digest::SHA256.hexdigest(JSON.generate([ drafts_listed.closed, *[ *drafts_listed.drafts, draft_here ].compact.map { [ it.name, it.stamp ] }, *preview_here.mark ]))
    end

    # Each is looked at once a request.
    def drafts_listed = @drafts_listed ||= Extension::Draft.listing
    def draft_here = @draft_here ||= Extension::Draft.find(draft_name)
    def preview_here = @preview_here ||= Extension::Draft::Preview.new(draft_here)

    def show_drafts(**)
      set_drafts
      render("configurations/extension_requests/show", **)
    end
end
