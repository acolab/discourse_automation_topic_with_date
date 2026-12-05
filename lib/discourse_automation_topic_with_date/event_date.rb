# frozen_string_literal: true

module DiscourseAutomationTopicWithDate
  # The date shown by the {{date}} placeholder: the day of the event the
  # topic announces, which is the posting day when it isn't announced in
  # advance.
  module EventDate
    def self.valid_days_in_advance?(days_in_advance)
      days_in_advance.blank? || days_in_advance.to_s.match?(/\A\d+\z/)
    end

    def self.compute(posting_time:, timezone:, days_in_advance:)
      posting_time.in_time_zone(timezone).to_date + days_in_advance
    end
  end
end
