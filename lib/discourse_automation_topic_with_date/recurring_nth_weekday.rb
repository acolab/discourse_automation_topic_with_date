# frozen_string_literal: true

module DiscourseAutomationTopicWithDate
  # Schedules automations on a recurring "Nth weekday of the month" basis
  # (eg. the 3rd Tuesday), which discourse-automation's built-in "recurring"
  # trigger cannot express since its monthly frequency only repeats on the
  # same day-of-month as the start date.
  module RecurringNthWeekday
    ORDINALS = { "first" => 1, "second" => 2, "third" => 3, "fourth" => 4, "last" => -1 }.freeze
    WEEKDAYS = {
      "monday" => "MO",
      "tuesday" => "TU",
      "wednesday" => "WE",
      "thursday" => "TH",
      "friday" => "FR",
      "saturday" => "SA",
      "sunday" => "SU",
    }.freeze

    def self.valid_timezone?(timezone)
      timezone.present? && ActiveSupport::TimeZone[timezone].present?
    end

    # The occurrence and the time of day are computed in `timezone`, so the
    # trigger keeps the same local time across daylight saving changes and
    # picks the weekday as seen locally, not in UTC.
    def self.next_trigger_date(start_date:, ordinal:, weekday:, timezone:, now:)
      byday = "#{ORDINALS.fetch(ordinal)}#{WEEKDAYS.fetch(weekday)}"

      # The window must cover both `now` and `start_date` (whichever set of
      # fields changed can put either one first) plus a couple of months, so
      # it always contains an occurrence past `now`, however far `start_date`
      # is from today.
      window_end = [now, start_date].max + 2.months

      RRule::Rule
        .new("FREQ=MONTHLY;BYDAY=#{byday}", dtstart: start_date, tzid: timezone)
        .between(start_date, window_end)
        .find { |date| date > now }
    end

    def self.setup_pending_automation(automation, fields, previous_fields)
      start_date = fields.dig("start_date", "value")
      ordinal = fields.dig("ordinal", "value")
      weekday = fields.dig("weekday", "value")
      timezone = fields.dig("timezone", "value")

      if !start_date || !ordinal || !weekday || !valid_timezone?(timezone)
        automation.pending_automations.destroy_all
        return
      end

      previous_start_date = previous_fields&.dig("start_date", "value")
      previous_ordinal = previous_fields&.dig("ordinal", "value")
      previous_weekday = previous_fields&.dig("weekday", "value")
      previous_timezone = previous_fields&.dig("timezone", "value")

      if previous_start_date != start_date || previous_ordinal != ordinal ||
           previous_weekday != weekday || previous_timezone != timezone
        automation.pending_automations.destroy_all
      elsif automation.pending_automations.present?
        return
      end

      next_trigger_date =
        next_trigger_date(
          start_date: Time.parse(start_date),
          ordinal: ordinal,
          weekday: weekday,
          timezone: timezone,
          now: Time.zone.now,
        )

      automation.pending_automations.create!(execute_at: next_trigger_date) if next_trigger_date
    end
  end
end
