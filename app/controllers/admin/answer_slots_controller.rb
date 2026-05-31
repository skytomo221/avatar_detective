module Admin
  class AnswerSlotsController < BaseController
    before_action :set_answer_slot

    def update
      if @answer_slot.update(answer_slot_params)
        redirect_to admin_submission_path(@answer_slot.submission), notice: t("admin.answer_slots.updated")
      else
        redirect_to admin_submission_path(@answer_slot.submission), alert: @answer_slot.errors.full_messages.to_sentence
      end
    end

    def mark_processing
      @answer_slot.mark_processing!(actor: current_user)
      redirect_to admin_submission_path(@answer_slot.submission), notice: t("admin.answer_slots.updated")
    end

    def mark_unknown
      @answer_slot.mark_unknown!(actor: current_user, note: params[:note])
      redirect_to admin_submission_path(@answer_slot.submission), notice: t("admin.answer_slots.updated")
    end

    def mark_skipped
      @answer_slot.mark_skipped!(actor: current_user, note: params[:note])
      redirect_to admin_submission_path(@answer_slot.submission), notice: t("admin.answer_slots.updated")
    end

    def requeue
      @answer_slot.requeue!(actor: current_user)
      redirect_to admin_submission_path(@answer_slot.submission), notice: t("admin.answer_slots.updated")
    end

    private

    def set_answer_slot
      @answer_slot = AnswerSlot.find(params[:id])
    end

    def answer_slot_params
      params.require(:answer_slot).permit(:note)
    end
  end
end
