module Admin
  class AgreementsController < BaseController
    def create
      subject = find_subject
      agreement = AgreementCreator.call(user: current_user, subject: subject, kind: params[:kind])

      redirect_to admin_submission_path(submission_for(subject)), notice: t("admin.agreements.created")
    rescue AgreementCreator::AgreementError => error
      redirect_back fallback_location: admin_dashboard_path, alert: error.message
    end

    def destroy
      agreement = Agreement.find(params[:id])
      submission = submission_for(agreement.subject)

      ActivityLogger.call(
        actor: current_user,
        subject: agreement,
        action: "agreement.deleted",
        metadata: {
          agreement_id: agreement.id,
          subject_type: agreement.subject_type,
          subject_id: agreement.subject_id,
          kind: agreement.kind
        }
      )
      agreement.destroy!

      redirect_to admin_submission_path(submission), notice: t("admin.agreements.deleted")
    end

    private

    def find_subject
      case params[:subject_type]
      when "Answer"
        Answer.find(params[:subject_id])
      when "AnswerSlot"
        AnswerSlot.find(params[:subject_id])
      else
        raise AgreementCreator::AgreementError, t("errors.messages.invalid_agreement_target")
      end
    end

    def submission_for(subject)
      case subject
      when Answer
        subject.answer_slot.submission
      when AnswerSlot
        subject.submission
      end
    end
  end
end
