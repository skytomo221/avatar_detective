module ApplicationHelper
  def answer_slot_status_label(status)
    t("statuses.answer_slot.#{status}", default: status.to_s.humanize)
  end

  def submission_status_label(status)
    t("statuses.submission.#{status}", default: status.to_s.humanize)
  end

  def answer_category_name(answer_category, locale: I18n.locale)
    answer_category.display_name(locale: locale)
  end

  def format_datetime(value)
    value ? l(value, format: :short) : "-"
  end

  def locale_switch_links
    safe_join(
      I18n.available_locales.map do |locale|
        link_to t("locales.#{locale}"), url_for(request.query_parameters.merge(locale: locale))
      end,
      " / "
    )
  end
end
