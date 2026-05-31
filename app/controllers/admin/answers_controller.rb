module Admin
  class AnswersController < BaseController
    before_action :set_answer, only: %i[edit update destroy]

    def create
      answer_slot = AnswerSlot.find(params[:answer_slot_id])
      AnswerCreator.call(
        answer_slot: answer_slot,
        actor: current_user,
        attributes: answer_params.to_h.symbolize_keys
      )

      redirect_to admin_submission_path(answer_slot.submission), notice: t("admin.answers.created")
    rescue ActiveRecord::RecordInvalid => error
      redirect_to admin_submission_path(answer_slot.submission), alert: error.record.errors.full_messages.to_sentence
    end

    def edit
    end

    def update
      if @answer.update(answer_params)
        ActivityLogger.call(
          actor: current_user,
          subject: @answer,
          action: "answer.updated",
          metadata: answer_metadata
        )
        redirect_to admin_submission_path(@answer.answer_slot.submission), notice: t("admin.answers.updated")
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      submission = @answer.answer_slot.submission
      ActivityLogger.call(
        actor: current_user,
        subject: @answer,
        action: "answer.deleted",
        metadata: answer_metadata
      )
      @answer.destroy!
      redirect_to admin_submission_path(submission), notice: t("admin.answers.deleted")
    end

    private

    def set_answer
      @answer = Answer.find(params[:id])
    end

    def answer_params
      params.require(:answer).permit(:name, :url, :confidence, :position, :target_label)
    end

    def answer_metadata
      {
        submission_id: @answer.answer_slot.submission_id,
        answer_slot_id: @answer.answer_slot_id,
        answer_id: @answer.id,
        answer_category_key: @answer.answer_slot.answer_category.key
      }
    end
  end
end
