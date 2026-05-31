class AbuseReportsController < ApplicationController
  before_action :set_submission

  def new
    @abuse_report = @submission.abuse_reports.new
  end

  def create
    @abuse_report = @submission.abuse_reports.new(abuse_report_params)

    if @abuse_report.save
      ActivityLogger.call(
        actor: nil,
        subject: @abuse_report,
        action: "abuse_report.created",
        metadata: {
          submission_id: @submission.id,
          reason: @abuse_report.reason
        }
      )
      redirect_to case_path(@submission, locale: I18n.locale), notice: t("abuse_reports.created")
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def set_submission
    @submission = Submission.find_by!(uuid: params[:case_uuid])
  end

  def abuse_report_params
    params.require(:abuse_report).permit(:reason, :body, :contact)
  end
end
