# Decisões' words (K-03): the page's line, with how many decisions there are and how many were superseded.
module DecisionsHelper
  def decisions_purpose(decisions)
    if decisions.any?
      t("decisions.index.purpose_count", decisions: t("decisions.index.count", count: decisions.size),
        superseded: t("decisions.index.superseded", count: decisions.count { it.status == "substituida" }))
    else
      t("decisions.index.purpose")
    end
  end
end
