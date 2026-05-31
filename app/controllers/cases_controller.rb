class CasesController < ApplicationController
  rate_limit to: 10,
    within: 5.minutes,
    only: :create,
    with: -> { redirect_to new_case_path(locale: I18n.locale), alert: t("errors.messages.too_many_requests") }

  def new
  end

  def create
    submission = PublicSubmissionCreator.call(
      uploaded_file: params[:image],
      note: params[:note],
      request: request
    )

    redirect_to case_path(submission, locale: I18n.locale), notice: t("cases.created")
  rescue PublicSubmissionCreator::ValidationError => error
    flash.now[:alert] = error.message
    render :new, status: :unprocessable_entity
  end

  def show
    @submission = Submission
      .includes(answer_slots: [ :answer_category, :answers ])
      .find_by!(uuid: params[:uuid])

    if @submission.purged_or_removed?
      render :gone, status: :gone
      return
    end

    @answer_slots = @submission.answer_slots.sort_by { |slot| slot.answer_category.position }
  end
end
