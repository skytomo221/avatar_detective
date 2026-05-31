module Admin
  class DashboardController < BaseController
    def show
      @queued_count = Submission.with_slot_status(:queued).count
      @processing_count = Submission.with_slot_status(:processing).count
      @recent_submissions = Submission.order(submitted_at: :desc).limit(10)
      @metadata_candidate_submissions = Submission
        .joins(answer_slots: :metadata_candidates)
        .distinct
        .order(submitted_at: :desc)
        .limit(10)
      @recent_activity_logs = visible_activity_logs.order(created_at: :desc).limit(10)
    end

    private

    def visible_activity_logs
      return ActivityLog.all if current_user.administrator?

      ActivityLog.where(actor: current_user)
    end
  end
end
