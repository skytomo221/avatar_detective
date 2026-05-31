module Admin
  class SubmissionsController < BaseController
    before_action :set_submission, only: %i[show mark_inappropriate purge_image]

    def index
      @submissions = Submission.includes(answer_slots: :answer_category).order(submitted_at: :desc)
      @submissions = @submissions.with_slot_status(params[:slot_status]) if params[:slot_status].present?
      @submissions = @submissions.where.not(image_purged_at: nil) if params[:filter] == "image_purged"
      @submissions = @submissions.where.not(removed_at: nil) if params[:filter] == "removed"
    end

    def show
      @answer_slots = @submission.answer_slots
        .includes(:answer_category, :answers, :metadata_candidates, :agreements, :assigned_to)
        .sort_by { |slot| slot.answer_category.position }
      @activity_logs = ActivityLog
        .where("metadata ->> 'submission_id' = ?", @submission.id.to_s)
        .order(created_at: :desc)
        .limit(30)
    end

    def purge_image
      SubmissionImagePurger.call(
        submission: @submission,
        actor: current_user,
        reason: params[:reason].presence || "manual",
        triggered_by: "Admin::SubmissionsController#purge_image"
      )

      redirect_to admin_submission_path(@submission), notice: t("admin.submissions.image_purged")
    end

    def mark_inappropriate
      SubmissionRemover.call(
        submission: @submission,
        actor: current_user,
        reason: params[:reason].presence || "manual"
      )

      redirect_to admin_submission_path(@submission), notice: t("admin.submissions.removed")
    end

    private

    def set_submission
      @submission = Submission.find_by!(uuid: params[:id])
    end
  end
end
