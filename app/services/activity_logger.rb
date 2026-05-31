class ActivityLogger
  def self.call(...)
    new(...).call
  end

  def initialize(actor:, subject:, action:, metadata: {})
    @actor = actor
    @subject = subject
    @action = action
    @metadata = metadata || {}
  end

  def call
    ActivityLog.create!(
      actor: @actor,
      subject: @subject,
      action: @action,
      metadata: @metadata
    )
  end
end
