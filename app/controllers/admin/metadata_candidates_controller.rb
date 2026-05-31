module Admin
  class MetadataCandidatesController < BaseController
    before_action :set_metadata_candidate

    def adopt
      answer = MetadataCandidateAdopter.call(metadata_candidate: @metadata_candidate, actor: current_user)
      redirect_to admin_submission_path(answer.answer_slot.submission), notice: t("admin.metadata_candidates.adopted")
    end

    def ignore
      ActivityLogger.call(
        actor: current_user,
        subject: @metadata_candidate,
        action: "metadata_candidate.ignored",
        metadata: {
          submission_id: @metadata_candidate.answer_slot.submission_id,
          answer_slot_id: @metadata_candidate.answer_slot_id,
          metadata_candidate_id: @metadata_candidate.id
        }
      )
      redirect_to admin_submission_path(@metadata_candidate.answer_slot.submission), notice: t("admin.metadata_candidates.ignored")
    end

    private

    def set_metadata_candidate
      @metadata_candidate = MetadataCandidate.find(params[:id])
    end
  end
end
